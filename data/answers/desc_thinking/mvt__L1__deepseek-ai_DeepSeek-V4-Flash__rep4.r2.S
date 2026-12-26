.globl mvt
mvt:
    # SysV: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save n in r12, and pointers in callee-saved regs
    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # x1
    movq  %rdx, %r14          # x2
    movq  %rcx, %r15          # y_1
    movq  %r8,  %rbx          # y_2
    movq  %r9,  %r10          # A

    # ---- First part: x1[i] += sum_j A[i][j] * y_1[j]  (rows) ----
    xorq  %r11, %r11          # i = 0
.Lrow_loop:
    cmpq  %r12, %r11
    jge   .Lrow_done

    # compute offset: row i => A + i*n
    movq  %r11, %rax
    imulq %r12, %rax
    leaq  (%r10,%rax,8), %rsi   # rsi = &A[i][0]

    # vectorized sum over j
    vxorpd %ymm1, %ymm1, %ymm1   # partial sum (8 doubles)
    xorq  %rcx, %rcx             # j = 0

    # check if we have at least 8 elements
    cmpq  $8, %r12
    jl    .Lrow_scalar_only

.Lrow_inner:
    # process in chunks of 8 while at least 8 remain
    movq  %r12, %rax
    subq  %rcx, %rax           # remaining = n - j
    cmpq  $8, %rax
    jl    .Lrow_remaining

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq  $8, %rcx
    jmp   .Lrow_inner

.Lrow_remaining:
    # handle remaining elements (0-7) scalar
.Lrow_scalar_only:
    cmpq  %r12, %rcx
    jge   .Lrow_inner_done

    vmovsd  (%rsi,%rcx,8), %xmm2   # A[i][j]
    vmovsd  (%r15,%rcx,8), %xmm3   # y_1[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq  %rcx
    jmp   .Lrow_scalar_only

.Lrow_inner_done:
    # horizontal add ymm1 -> sum
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # x1[i] += sum
    vmovsd  (%r13,%r11,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r11,8)

    incq  %r11
    jmp   .Lrow_loop
.Lrow_done:

    # ---- Second part: x2[i] += sum_j A[j][i] * y_2[j]  (columns) ----
    xorq  %r11, %r11          # i = 0
.Lcol_loop:
    cmpq  %r12, %r11
    jge   .Lcol_done

    vxorpd %xmm1, %xmm1, %xmm1   # scalar sum
    xorq  %rcx, %rcx          # j = 0

.Lcol_inner:
    cmpq  %r12, %rcx
    jge   .Lcol_inner_done

    # A[j][i] = A[j*n + i]
    movq  %rcx, %rax
    imulq %r12, %rax
    addq  %r11, %rax          # index = j*n + i
    vmovsd  (%r10,%rax,8), %xmm2   # load A[j][i]
    vmovsd  (%rbx,%rcx,8), %xmm3   # load y_2[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq  %rcx
    jmp   .Lcol_inner

.Lcol_inner_done:
    # x2[i] += sum
    vmovsd  (%r14,%r11,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r11,8)

    incq  %r11
    jmp   .Lcol_loop
.Lcol_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
