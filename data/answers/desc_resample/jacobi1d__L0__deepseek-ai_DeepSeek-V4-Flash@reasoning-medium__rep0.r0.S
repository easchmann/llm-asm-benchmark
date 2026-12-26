    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load arguments to callee-saved registers
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # Load constants: 1/3 scalar and vector
    movsd   .LC0(%rip), %xmm14      # scalar 1/3
    vmovupd .LC0(%rip), %ymm15      # vector [1/3,1/3,1/3,1/3]

    test    %r12, %r12
    jle     .Lend

.Lt_loop:
    # ----- B update: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -----
    mov     %r13, %rax
    sub     $2, %rax                # cnt = n-2
    mov     %rax, %rcx              # keep cnt
    shr     $2, %rax                # blocks = cnt / 4
    mov     %rax, %rbx              # blocks
    and     $3, %rcx                # remainder = cnt % 4
    mov     %rcx, %rdx              # remainder count

    # Prepare pointers: src = A, dst = B+1 (i=1)
    mov     %r14, %r8               # r8 = A
    lea     8(%r15), %r9            # r9 = B + 8

    xor     %rsi, %rsi
    test    %rbx, %rbx
    jz      .L_B_scalar

.L_B_vec:
    vmovupd (%r8), %ymm0            # A[i-1..i+2]
    vmovupd 8(%r8), %ymm1           # A[i..i+3]
    vmovupd 16(%r8), %ymm2          # A[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm0, %ymm15, %ymm0
    vmovupd %ymm0, (%r9)            # store B[i..i+3]
    add     $32, %r8
    add     $32, %r9
    inc     %rsi
    cmp     %rsi, %rbx
    jl      .L_B_vec

.L_B_scalar:
    test    %rdx, %rdx
    jz      .L_B_done
.L_B_scalar_loop:
    movsd   (%r8), %xmm0
    addsd   8(%r8), %xmm0
    addsd   16(%r8), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .L_B_scalar_loop
.L_B_done:

    # ----- A update: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -----
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, %rcx
    shr     $2, %rax
    mov     %rax, %rbx
    and     $3, %rcx
    mov     %rcx, %rdx

    # Prepare pointers: src = B, dst = A+8
    mov     %r15, %r8               # r8 = B
    lea     8(%r14), %r9            # r9 = A + 8

    xor     %rsi, %rsi
    test    %rbx, %rbx
    jz      .L_A_scalar

.L_A_vec:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm0, %ymm15, %ymm0
    vmovupd %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    inc     %rsi
    cmp     %rsi, %rbx
    jl      .L_A_vec

.L_A_scalar:
    test    %rdx, %rdx
    jz      .L_A_done
.L_A_scalar_loop:
    movsd   (%r8), %xmm0
    addsd   8(%r8), %xmm0
    addsd   16(%r8), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .L_A_scalar_loop
.L_A_done:

    dec     %r12
    jnz     .Lt_loop

.Lend:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .size jacobi1d, .-jacobi1d
