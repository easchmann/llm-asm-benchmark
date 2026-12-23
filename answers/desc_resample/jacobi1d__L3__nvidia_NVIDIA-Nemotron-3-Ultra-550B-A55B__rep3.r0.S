.section .rodata
.align 8
one_third:
    .double 0.33333333333333331   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    # Arguments (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rsi, %rbx        # rbx = n
    mov     %rdi, %rbp        # rbp = tsteps
    mov     %rdx, %r12        # r12 = A
    mov     %rcx, %r13        # r13 = B

    # Broadcast 1/3 to all lanes of ymm15 (caller-saved, no need to preserve)
    vbroadcastsd  one_third(%rip), %ymm15

.outer_loop:
    # ---------------------------------------------------------
    # Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ---------------------------------------------------------
    lea     8(%r12), %rsi             # src = A + 8 (i=1)
    lea     8(%r13), %rdi             # dst = B + 8
    mov     %rbx, %rax
    sub     $5, %rax
    shl     $3, %rax                  # (n-5)*8
    add     %r12, %rax
    mov     %rax, %r8                 # r8 = vector loop end pointer (A + (n-5)*8)
    mov     %rbx, %rax
    sub     $2, %rax
    shl     $3, %rax                  # (n-2)*8
    add     %r12, %rax
    mov     %rax, %r9                 # r9 = scalar loop end pointer (A + (n-2)*8)

.vec_loop_B:
    cmp     %r8, %rsi
    jg      .scalar_loop_B            # if rsi > r8, no more full vectors

    vmovupd (%rsi,-8), %ymm0          # A[i-1 .. i+2]
    vmovupd (%rsi), %ymm1             # A[i .. i+3]
    vmovupd 8(%rsi), %ymm2            # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0      # multiply by 1/3
    vmovupd %ymm0, (%rdi)             # store to B[i .. i+3]

    add     $32, %rsi                 # advance by 4 doubles (32 bytes)
    add     $32, %rdi
    jmp     .vec_loop_B

.scalar_loop_B:
    cmp     %r9, %rsi
    jg      .done_B                   # if rsi > r9, done with B update

    vmovsd  (%rsi,-8), %xmm0          # A[i-1]
    vaddsd  (%rsi), %xmm0, %xmm0      # + A[i]
    vaddsd  8(%rsi), %xmm0, %xmm0     # + A[i+1]
    vmulsd  %xmm15, %xmm0, %xmm0      # * 1/3 (xmm15 low 64 bits = 1/3)
    vmovsd  %xmm0, (%rdi)             # store to B[i]

    add     $8, %rsi
    add     $8, %rdi
    jmp     .scalar_loop_B

.done_B:
    # ---------------------------------------------------------
    # Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ---------------------------------------------------------
    lea     8(%r13), %rsi             # src = B + 8
    lea     8(%r12), %rdi             # dst = A + 8
    mov     %rbx, %rax
    sub     $5, %rax
    shl     $3, %rax
    add     %r13, %rax
    mov     %rax, %r8                 # vector loop end pointer (B + (n-5)*8)
    mov     %rbx, %rax
    sub     $2, %rax
    shl     $3, %rax
    add     %r13, %rax
    mov     %rax, %r9                 # scalar loop end pointer (B + (n-2)*8)

.vec_loop_A:
    cmp     %r8, %rsi
    jg      .scalar_loop_A

    vmovupd (%rsi,-8), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    add     $32, %rsi
    add     $32, %rdi
    jmp     .vec_loop_A

.scalar_loop_A:
    cmp     %r9, %rsi
    jg      .done_A

    vmovsd  (%rsi,-8), %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vaddsd  8(%rsi), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    add     $8, %rsi
    add     $8, %rdi
    jmp     .scalar_loop_A

.done_A:
    dec     %rbp
    jnz     .outer_loop

    # Restore callee-saved registers and return
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size jacobi1d, .-jacobi1d
