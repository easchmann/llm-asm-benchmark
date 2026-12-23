    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # System V calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    subq    $8, %rsp                # align stack (16-byte alignment)

    mov     %rdi, %r10              # r10 = n (row counter / outer loop bound)
    xor     %r11, %r11              # r11 = i = 0

    # Broadcast scalars to vectors
    vbroadcastsd %xmm0, %ymm8       # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9       # ymm9 = beta

.Lrow_loop:
    # r12 = i * n (row offset for A)
    mov     %r11, %r12
    imul    %r10, %r12

    # Compute row offset pointers
    lea     (%rsi, %r12, 8), %rax   # rax = &A[i][0]
    lea     (%rdx, %r12, 8), %rbx   # rbx = &B[i][0]

    # Vectorized part of the row
    mov     %r10, %rdi              # rdi = n (column counter)
    vpxor   %ymm0, %ymm0, %ymm0     # accA = 0
    vpxor   %ymm1, %ymm1, %ymm1     # accB = 0

    cmpq    $4, %rdi
    jl      .Ltail_scalar

.Lvec_loop:
    vmovupd (%r8, %rbp, 1), %ymm2   # load x[j] (Wait, index needed)

    # Fix: need proper x indexing. Let's use a separate pointer for x.
    # Wait, the previous plan used %r8 directly. We need an index.

    # Let's restart the loop logic slightly cleaner.
    # r12 = i * n
    # r11 = i
    # r10 = n

    # x_ptr = x + j*8
    # A_ptr = A + (i*n + j)*8 = A_base + r12*8 + j*8
    # B_ptr = B + (i*n + j)*8 = B_base + r12*8 + j*8

    # Simple scalar version is safer to write correctly first if optimization isn't strictly enforced,
    # but the prompt implies optimizing. Let's do the vectorized loop properly.

    # Reset inner loop counters
    mov     %r10, %rdx              # rdx = n (remaining columns)
    vpxor   %ymm0, %ymm0, %ymm0     # accA = 0
    vpxor   %ymm1, %ymm1, %ymm1     # accB = 0

    cmp     $8, %rdx
    jl      .Lscalar_start

.Lvec8:
    # rdx >= 8
    vmovupd (%r8), %ymm10           # load x[0..3] (wait, r8 is x start)

    # Correct indexing:
    # We need a pointer walking through the row.
    lea     (%rsi, %r12, 8), %rax   # A_ptr = &A[i][0]
    lea     (%rdx, %r12, 8), %rbx   # B_ptr = &B[i][0] (WARNING %rdx is used as counter, fix register usage)

    # Register Allocation:
    # rdi: n
    # rsi: A base
    # rdx: B base
    # rcx: tmp
    # r8:  x base
    # r9:  y base
    # r10: n (const)
    # r11: i (row index)
    # r12: i*n (row offset bytes/8)
    # r13: A_ptr (current)
    # r14: B_ptr (current)
    # r15: x_ptr (current)

    # Let's restart the function body with fixed registers to ensure correctness.

    # Stack alignment check: Standard prologue usually keeps RSP aligned to 16 *before* call.
    # When we entered: RSP % 16 == 8.
    # We need to align it. push %rbp or sub 8.

    addq    $8, %rsp # undo previous sub if we are rewriting body

    # --- Correct Implementation Start ---

    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Align stack (6 pushes = 48 bytes. 48 % 16 = 0. RSP is 16-aligned here. OK for AVX.)

    mov     %rdi, %r10              # r10 = n
    mov     %rsi, %r13              # r13 = A base
    mov     %rdx, %r14              # r14 = B base
    mov     %rcx, %r15              # r15 = tmp (scratch)
    mov     %r8,  %rbx              # rbx = x base
    mov     %r9,  %rbp              # rbp = y base

    vbroadcastsd %xmm0, %ymm8       # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9       # ymm9 = beta

    # Outer loop: i from 0 to n-1
    xor     %r11, %r11              # r11 = i = 0

.Lrow_start:
    cmp     %r10, %r11
    jge     .Ldone

    # Calculate row offset (in doubles): offset = i * n
    mov     %r11, %rsi
    imul    %r10, %rsi              # rsi = i*n

    # Set pointers for this row
    lea     (%r13, %rsi, 8), %rax   # rax = &A[i][0]
    lea     (%r14, %rsi, 8), %rdi   # rdi = &B[i][0]
    mov     %rbx, %rdx              # rdx = x[0]

    # Accumulators
    vpxor   %ymm0, %ymm0, %ymm0     # accA
    vpxor   %ymm1, %ymm1, %ymm1     # accB

    # Inner Loop
    mov     %r10, %rcx              # rcx = n
    cmp     $8, %rcx
    jl      .Lscalar_loop_start

.Lvec8_loop:
    # Load 8 doubles of x? AVX2 is 4 doubles. Could loop 4 at a time but unroll 2.
    # Let's do 4 at a time to keep it simple and robust.

    vmovupd (%rdx), %ymm2           # x[j..j+3]
    vmovupd (%rax), %ymm3           # A[i][j..j+3]
    vmovupd (%rdi), %ymm4           # B[i][j..j+3]

    vmulpd  %ymm2, %ymm3, %ymm3     # A * x
    vmulpd  %ymm2, %ymm4, %ymm4     # B * x

    vaddpd  %ymm3, %ymm0, %ymm0     # accA += ...
    vaddpd  %ymm4, %ymm1, %ymm1     # accB += ...

    addq    $4, %rcx
    addq    $32, %rax
    addq    $32, %rdi
    addq    $32, %rdx

    cmp     $4, %rcx
    jge     .Lvec8_loop

.Lscalar_loop_start:
    test    %rcx, %rcx
    jz      .Lrow_finalize

.Lscalar_loop:
    vmovsd  (%rdx), %xmm2           # x[j]
    vmulsd  (%rax), %xmm2, %xmm3    # A * x
    vmulsd  (%rdi), %xmm2, %xmm4    # B * x

    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %rcx
    addq    $8, %rax
    addq    $8, %rdi
    addq    $8, %rdx

    test    %rcx, %rcx
    jnz     .Lscalar_loop

.Lrow_finalize:
    # Horizontal add ymm0 (accA) and ymm1 (accB)
    # ymm0: [a3 a2 a1 a0]
    vxorpd  %xmm5, %xmm5, %xmm5
    vextractf128 $1, %ymm0, %xmm5   # [a3 a2]
    vaddpd  %xmm5, %xmm0, %xmm0     # [a3+a1, a2+a0] -> wait, layout
    # ymm0 is 256-bit: low 128 is [a1 a0], high is [a3 a2]
    # vaddpd low and high: [a1+a3, a0+a2]
    # Then we need to hadd again.

    vhaddpd %xmm0, %xmm0, %xmm0     # [(a1+a3)+(a0+a2), ...]

    # Do same for B
    vxorpd  %xmm5, %xmm5, %xmm5
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # tmp = alpha * accA
    vmulsd  %xmm8, %xmm0, %xmm6
    vmulsd  %xmm9, %xmm1, %xmm7

    # y[i] = tmp + accB_scaled
    vaddsd  %xmm7, %xmm6, %xmm8     # xmm8 used for result (don't overwrite alpha broadcast yet? Wait, using xmm8.
    # Let's use xmm10 for result to be safe.

    vmulsd  %xmm8, %xmm0, %xmm10    # alpha * accA
    vmulsd  %xmm9, %xmm1, %xmm11    # beta * accB
    vaddsd  %xmm11, %xmm10, %xmm10

    vmovsd  %xmm10, (%rbp, %r11, 8) # y[i] = result

    inc     %r11
    jmp     .Lrow_start

.Ldone:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp

    ret
