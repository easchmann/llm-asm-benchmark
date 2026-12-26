# gesummv: y[i] = alpha * (A*x)[i] + beta * (B*x)[i]; tmp[i] = (A*x)[i]
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512), no calls.

        .text
        .globl gesummv
        .type gesummv, @function

# Arguments:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
gesummv:
        pushq %rbp
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15

        movq %rdi, %rbp            # rbp = n
        movq %rsi, %r12            # r12 = current A row pointer
        movq %rdx, %r13            # r13 = current B row pointer
        movq %rcx, %r14            # r14 = current tmp pointer
        xorl %r15d, %r15d          # i = 0

.Lrow_loop:
        cmpq %rbp, %r15
        jae .Ldone

        # accumulators: ymm2 = dot(A_row, x), ymm3 = dot(B_row, x)
        vxorpd %ymm2, %ymm2, %ymm2
        vxorpd %ymm3, %ymm3, %ymm3

        # vector element count = n - (n & 3)
        movq %rbp, %rax
        movq %rbp, %rdi
        andq $3, %rdi              # remainder count
        subq %rdi, %rax            # rax = elements processed by vector loop
        xorl %edi, %edi            # j = 0

.Lvec_loop:
        cmpq %rax, %rdi
        je .Ltail

        vmovupd (%r12,%rdi,8), %ymm4
        vmulpd  (%r8,%rdi,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd (%r13,%rdi,8), %ymm4
        vmulpd  (%r8,%rdi,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq $4, %rdi
        jmp .Lvec_loop

.Ltail:
        cmpq %rbp, %rdi
        jae .Lrow_end

        vmovsd (%r12,%rdi,8), %xmm4
        vmulsd (%r8,%rdi,8), %xmm4, %xmm4
        vaddsd %xmm4, %xmm2, %xmm2

        vmovsd (%r13,%rdi,8), %xmm4
        vmulsd (%r8,%rdi,8), %xmm4, %xmm4
        vaddsd %xmm4, %xmm3, %xmm3

        incq %rdi
        jmp .Ltail

.Lrow_end:
        # horizontal sum of ymm2 -> tmp[i] = sum_j A[i][j]*x[j]
        vextractf128 $1, %ymm2, %xmm4
        vaddpd   %xmm4, %xmm2, %xmm2
        vhaddpd  %xmm2, %xmm2, %xmm2
        vmovsd   %xmm2, (%r14)

        # horizontal sum of ymm3 -> sum_j B[i][j]*x[j]
        vextractf128 $1, %ymm3, %xmm4
        vaddpd   %xmm4, %xmm3, %xmm3
        vhaddpd  %xmm3, %xmm3, %xmm3

        # y[i] = alpha * tmp[i] + beta * sumB
        vmulsd %xmm0, %xmm2, %xmm2
        vmulsd %xmm1, %xmm3, %xmm3
        vaddsd %xmm3, %xmm2, %xmm2
        vmovsd %xmm2, (%r9)

        # advance pointers to next row / next element
        addq $8, %r14
        addq $8, %r9
        leaq (%r12,%rbp,8), %r12
        leaq (%r13,%rbp,8), %r13

        incq %r15
        jmp .Lrow_loop

.Ldone:
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbp
        ret

        .size gesummv, .-gesummv
