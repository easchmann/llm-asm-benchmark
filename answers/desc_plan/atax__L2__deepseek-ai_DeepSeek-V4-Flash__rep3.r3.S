    .text
    .globl atax

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9

atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # x
    movq %r8, %rbp           # y
    movq %r9, %rbx           # tmp

    # Compute row byte stride: 8*n
    movq %r13, %rax
    shlq $3, %rax            # rax = 8*n
    movq %rax, %r10

    # ------------------------------------------------------------
    # Phase 1: tmp[i] = sum_j A[i*n + j] * x[j],  i in [0,m)
    # ------------------------------------------------------------
    xorq %rdi, %rdi          # i = 0
.L1_outer:
    cmpq %r12, %rdi
    jge .L1_done

    # row base for this i: A + i*8*n   (A row pointer in %r11)
    movq %r14, %r11
    vxorpd %ymm2, %ymm2, %ymm2   # vector accumulator = 0
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator = 0 (for remainder)

    # inner vector loop over j in steps of 4:
    movq $0, %rsi            # j = 0
    movq %r13, %rax
    subq $3, %rax            # rax = n-3 (last j that can start a vector of 4)
    cmpq %rax, %rsi
    jg .L1_vector_done

.L1_vector_loop:
    vmovupd (%r11,%rsi,8), %ymm0      # A[i][j..j+3]
    vmovupd (%r15,%rsi,8), %ymm1      # x[j..j+3]
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rsi
    cmpq %rax, %rsi
    jle .L1_vector_loop

.L1_vector_done:
    # horizontal reduction of ymm2 into scalar
    vextractf128 $1, %ymm2, %xmm4      # xmm4 = upper half of ymm2
    vpermilpd $0b01, %xmm4, %xmm5      # xmm5 = [xmm4[1], xmm4[0]]
    vaddpd %xmm4, %xmm5, %xmm4        # xmm4 = [xmm4[0]+xmm4[1], xmm4[0]+xmm4[1]]
    vpermilpd $0b01, %xmm2, %xmm5      # xmm5 = [xmm2[1], xmm2[0]]
    vaddpd %xmm2, %xmm5, %xmm5        # xmm5 = [xmm2[0]+xmm2[1], xmm2[0]+xmm2[1]]
    vaddpd %xmm4, %xmm5, %xmm5        # xmm5 = sum of all 4 lanes in both positions
    vmovsd %xmm5, %xmm3, %xmm3        # add to scalar accumulator

    # scalar remainder: while j < n
    cmpq %r13, %rsi
    jge .L1_scalar_done
.L1_scalar_loop:
    vmovsd (%r11,%rsi,8), %xmm0
    vmovsd (%r15,%rsi,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    incq %rsi
    cmpq %r13, %rsi
    jl .L1_scalar_loop
.L1_scalar_done:

    # store tmp[i]
    vmovsd %xmm3, (%rbx,%rdi,8)

    incq %rdi
    jmp .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Phase 2: y = A^T * tmp  implemented as:
    #   for i in [0,m):
    #     for j in [0,n): y[j] += tmp[i] * A[i*n + j]
    # ------------------------------------------------------------
    # zero y[0..n-1]
    xorq %rsi, %rsi          # j = 0
    movq %r13, %rax
    subq $3, %rax            # n-3
    cmpq %rax, %rsi
    jg .L2_zero_scalar
.L2_zero_vector:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rsi,8)
    addq $4, %rsi
    cmpq %rax, %rsi
    jle .L2_zero_vector
.L2_zero_scalar:
    cmpq %r13, %rsi
    jge .L2_zero_done
.L2_zero_scalar_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .L2_zero_scalar_loop
.L2_zero_done:

    # Now compute y += outer accumulate
    xorq %rdi, %rdi          # i = 0
.L2_outer:
    cmpq %r12, %rdi
    jge .L2_done

    # broadcast tmp[i] into all lanes of ymm3
    vbroadcastsd (%rbx,%rdi,8), %ymm3

    # row base for this i: A + i*8*n  -> %r11
    movq %r14, %r11
    movq $0, %rsi            # j = 0
    movq %r13, %rax
    subq $3, %rax
    cmpq %rax, %rsi
    jg .L2_inner_scalar

.L2_inner_vector:
    vmovupd (%r11,%rsi,8), %ymm0      # A[i][j..j+3]
    vmulpd %ymm3, %ymm0, %ymm0        # tmp[i] * A
    vmovupd (%rbp,%rsi,8), %ymm1      # y[j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rsi,8)
    addq $4, %rsi
    cmpq %rax, %rsi
    jle .L2_inner_vector

.L2_inner_scalar:
    cmpq %r13, %rsi
    jge .L2_inner_done
.L2_inner_scalar_loop:
    vmovsd (%r11,%rsi,8), %xmm0
    vmulsd (%rbx,%rdi,8), %xmm0, %xmm0   # tmp[i] * A
    vaddsd (%rbp,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .L2_inner_scalar_loop
.L2_inner_done:

    incq %rdi
    jmp .L2_outer
.L2_done:

    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
