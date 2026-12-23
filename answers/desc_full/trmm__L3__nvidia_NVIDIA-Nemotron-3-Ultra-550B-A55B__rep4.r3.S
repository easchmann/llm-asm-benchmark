.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    #   rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    movq    %rdi, %rbx        # rbx = m
    movq    %rsi, %rbp        # rbp = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B

    # Save alpha scalar in xmm7 (caller-saved), broadcast to ymm5 (caller-saved)
    vmovapd %xmm0, %xmm7              # xmm7 = alpha (scalar)
    vbroadcastsd %xmm0, %ymm5         # ymm5 = [alpha, alpha, alpha, alpha]

    # Precompute m8 = m*8, n8 = n*8 (byte strides)
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r15        # r15 = m8
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n8

    # Compute n4 = n/4, n_rem = n%4, store on stack
    subq    $16, %rsp
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx              # rax = n4, rdx = n_rem
    movq    %rax, (%rsp)      # n4
    movq    %rdx, 8(%rsp)     # n_rem

    # Outer loop over i = 0 .. m-1
    xorq    %r14, %r14        # i = 0
.loop_i:
    cmpq    %r14, %rbx
    jge     .end_i

    # B_i = B + i*n8 (pointer to row i of B)
    movq    %r14, %r11
    imulq   %r10, %r11        # i * n8
    addq    %r13, %r11        # r11 = B_i

    # Loop over column chunks (4 doubles = 32 bytes per chunk)
    xorq    %r8, %r8          # chunk = 0
.loop_chunk:
    movq    (%rsp), %rax      # n4
    cmpq    %r8, %rax
    jge     .end_chunk

    # chunk_offset = chunk * 32
    movq    %r8, %rax
    shlq    $5, %rax          # rax = chunk_offset

    # Load accumulator from B_i (diagonal contribution)
    vmovupd (%r11,%rax), %ymm0

    # Initialize k = i+1
    movq    %r14, %r9
    incq    %r9               # k = i+1

    # A_ptr = A + k*m8 + i8
    movq    %r9, %rsi
    imulq   %r15, %rsi        # k * m8
    movq    %r14, %rdx
    shlq    $3, %rdx          # i8
    addq    %rdx, %rsi
    addq    %r12, %rsi        # rsi = A_ptr

    # B_k_ptr = B + k*n8
    movq    %r9, %rdi
    imulq   %r10, %rdi        # k * n8
    addq    %r13, %rdi        # rdi = B_k_ptr

.loop_k:
    cmpq    %r9, %rbx
    jge     .end_k

    # Load A[k,i] and broadcast
    vmovsd  (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k][chunk] and FMA
    vmovupd (%rdi,%rax), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0

    # Advance pointers
    addq    %r15, %rsi        # A_ptr += m8
    addq    %r10, %rdi        # B_k_ptr += n8
    incq    %r9               # k++
    jmp     .loop_k

.end_k:
    # Scale by alpha and store result
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)

    # Next chunk
    incq    %r8
    jmp     .loop_chunk

.end_chunk:
    # Handle remainder columns (n % 4)
    movq    8(%rsp), %rcx     # n_rem
    testq   %rcx, %rcx
    jz      .next_i

    xorq    %rdx, %rdx        # remainder column index
.rem_loop:
    cmpq    %rdx, %rcx
    jge     .next_i

    # Byte offset of this column in the row: (n4*4 + rem_idx)*8
    movq    (%rsp), %rax      # n4
    shlq    $2, %rax          # n4*4
    addq    %rdx, %rax        # column index
    shlq    $3, %rax          # byte offset
    movq    %rax, %rsi        # save column offset

    # Load B[i][col]
    vmovsd  (%r11,%rsi), %xmm0

    # Initialize k = i+1
    movq    %r14, %r9
    incq    %r9               # k = i+1

    # A_ptr = A + k*m8 + i8
    movq    %r9, %rax
    imulq   %r15, %rax        # k * m8
    movq    %r14, %r8
    shlq    $3, %r8           # i8
    addq    %r8, %rax
    addq    %r12, %rax
    movq    %rax, %r9         # r9 = A_ptr

    # B_k_ptr = B + k*n8
    movq    %r9, %rax         # k is still in r9? Actually r9 now holds A_ptr. Need k again.
    # We have k in %r9 before we overwrote it? Let's recompute k from %r9? Better to keep k in a register.
    # We'll use %r8 for k in the remainder loop.
    # Re-initialize:
    movq    %r14, %r8
    incq    %r8               # k = i+1
    movq    %r8, %rax
    imulq   %r15, %rax        # k * m8
    movq    %r14, %r9
    shlq    $3, %r9           # i8
    addq    %r9, %rax
    addq    %r12, %rax
    movq    %rax, %r9         # r9 = A_ptr

    movq    %r8, %rax
    imulq   %r10, %rax        # k * n8
    addq    %r13, %rax
    movq    %rax, %rdi        # rdi = B_k_ptr

.rem_k_loop:
    cmpq    %r8, %rbx
    jge     .rem_k_done

    vmovsd  (%r9), %xmm4      # A[k,i]
    vmovsd  (%rdi,%rsi), %xmm7 # B[k][col]
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    %r15, %r9
    addq    %r10, %rdi
    incq    %r8
    jmp     .rem_k_loop

.rem_k_done:
    vmulsd  %xmm7, %xmm0, %xmm0   # scale by alpha (xmm7 holds alpha)
    vmovsd  %xmm0, (%r11,%rsi)    # store result

    incq    %rdx
    jmp     .rem_loop

.next_i:
    incq    %r14
    jmp     .loop_i

.end_i:
    # Clean up stack and restore registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
