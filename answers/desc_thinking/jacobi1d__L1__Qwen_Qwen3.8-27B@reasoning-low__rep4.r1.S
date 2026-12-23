    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .size jacobi1d, .-jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r12        # r12 = A pointer
    mov %rcx, %r13        # r13 = B pointer

    # r14 = n - 2 (number of interior elements)
    mov %rsi, %r14
    sub $2, %r14

    # r15 = (n-2) / 2 (number of AVX iterations per pass)
    mov %r14, %r15
    shr $1, %r15

    # Load 1/3 constant (both lanes) into ymm4 - use unaligned load
    vmovupd .Lconst_1_3, %ymm4

.Louter:
    # ---------- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    mov %r12, %rdx        # src base = A (load window starts at A[0])
    lea 8(%r13), %rcx     # dst base = B + 8 (first store is B[1])
    mov %r15, %rax        # AVX iteration count

.Lloop1:
    vmovupd 0(%rdx), %ymm0      # src[2k], src[2k+1]
    vmovupd 8(%rdx), %ymm1      # src[2k+1], src[2k+2]
    vmovupd 16(%rdx), %ymm2     # src[2k+2], src[2k+3]
    vaddpd %ymm1, %ymm2, %ymm1  # ymm1 = ymm1 + ymm2
    vaddpd %ymm0, %ymm1, %ymm1  # ymm1 = ymm0 + ymm1
    vmulpd %ymm4, %ymm1, %ymm1  # ymm1 = ymm1 * (1/3)
    vmovupd %ymm1, 0(%rcx)      # store 2 results
    add $16, %rdx
    add $16, %rcx
    dec %rax
    jnz .Lloop1

    # Scalar remainder for pass 1 (executed when n is odd, i.e. n-2 is odd)
    test $1, %rsi
    jz .Lpass2
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lconst_1_3_s, %xmm0
    movsd %xmm0, 0(%rcx)

.Lpass2:
    # ---------- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    mov %r13, %rdx        # src base = B
    lea 8(%r12), %rcx     # dst base = A + 8
    mov %r15, %rax

.Lloop2:
    vmovupd 0(%rdx), %ymm0
    vmovupd 8(%rdx), %ymm1
    vmovupd 16(%rdx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rcx)
    add $16, %rdx
    add $16, %rcx
    dec %rax
    jnz .Lloop2

    # Scalar remainder for pass 2
    test $1, %rsi
    jz .Ldone
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lconst_1_3_s, %xmm0
    movsd %xmm0, 0(%rcx)

.Ldone:
    dec %rdi
    jnz .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
    .align 32
.Lconst_1_3:
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
.Lconst_1_3_s:
    .quad 0x3FD5555555555555

    .section .note.GNU-stack,"",@progbits
