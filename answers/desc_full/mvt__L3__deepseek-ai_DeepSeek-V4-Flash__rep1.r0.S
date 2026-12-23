.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $8, %rsp           # align stack

    movq %rdi, %rbp         # n
    movq %rsi, %r12         # x1
    movq %rdx, %r13         # x2
    movq %rcx, %r14         # y_1
    movq %r8, %r15          # y_2
    movq %r9, %rbx          # A

    # ---- Compute x1 += A * y_1 ----
    xorq %r10, %r10         # i = 0
.L1_outer:
    cmpq %rbp, %r10
    jge .L1_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorq %r11, %r11            # j = 0
    movq %r10, %rax
    imulq %rbp, %rax           # i*n

.L1_inner:
    cmpq %rbp, %r11
    jge .L1_store

    # load A[i*n + j]
    movq %rax, %rcx
    addq %r11, %rcx
    vmovupd (%rbx,%rcx,8), %ymm1
    # load y_1[j]
    vmovupd (%r14,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    addq $4, %r11
    jmp .L1_inner

.L1_store:
    # sum is in %ymm0, store to x1[i]
    vmovupd %ymm0, (%r12,%r10,8)
    incq %r10
    jmp .L1_outer

.L1_done:

    # ---- Compute x2 += A^T * y_2 ----
    xorq %r10, %r10         # i = 0
.L2_outer:
    cmpq %rbp, %r10
    jge .L2_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorq %r11, %r11            # j = 0
    movq %r11, %rax
    imulq %rbp, %rax           # j*n

.L2_inner:
    cmpq %rbp, %r11
    jge .L2_store

    # load A[j*n + i]
    movq %rax, %rcx
    addq %r10, %rcx
    vmovupd (%rbx,%rcx,8), %ymm1
    # load y_2[j]
    vmovupd (%r15,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    addq $4, %r11
    movq %r11, %rax
    imulq %rbp, %rax
    jmp .L2_inner

.L2_store:
    vmovupd %ymm0, (%r13,%r10,8)
    incq %r10
    jmp .L2_outer

.L2_done:

    addq $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
