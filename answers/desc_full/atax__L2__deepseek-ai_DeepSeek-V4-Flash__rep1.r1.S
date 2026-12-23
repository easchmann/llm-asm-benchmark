.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  # align stack

    movq %rdi, %r13                # r13 = m
    movq %rsi, %r14                # r14 = n

    # ========== Step 1: tmp = A * x =====================================
    xorl %r12d, %r12d              # i = 0
.Ltmp_loop:
    cmpq %r13, %r12
    jge .Ltmp_done

    # compute row pointer = A + i*n
    movq %r12, %rbx
    imulq %r14, %rbx               # rbx = i*n
    leaq (%rdx,%rbx,8), %r15       # r15 = &A[i*n]

    vxorpd %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1     # second vector accumulator for unrolling

    movq %r14, %r10                # r10 = n
    subq $8, %r10
    jl .Ltmp_scalar_check          # if n < 8, skip 8-wide unrolled loop

    xorl %r11d, %r11d              # j = 0
.Ltmp_vec8:
    cmpq %r11, %r10
    jle .Ltmp_vec8_done
    vmovupd (%r15,%r11,8), %ymm2   # A[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm3   # x[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm0

    vmovupd 32(%r15,%r11,8), %ymm2 # A[j+4..j+7]
    vmovupd 32(%rcx,%r11,8), %ymm3 # x[j+4..j+7]
    vfmadd231pd %ymm3, %ymm2, %ymm1

    addq $8, %r11
    jmp .Ltmp_vec8

.Ltmp_vec8_done:
    vaddpd %ymm0, %ymm1, %ymm0     # combine the two vectors
    # horizontal sum of ymm0 -> low qword of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm1, %xmm2, %xmm0     # low 64-bit contains the sum

    # scalar remainder (for j from r11 to n-1)
    cmpq %r14, %r11
    jge .Ltmp_store

.Ltmp_rem:
    movsd (%r15,%r11,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    cmpq %r14, %r11
    jl .Ltmp_rem
    jmp .Ltmp_store

.Ltmp_scalar_check:
    # if n < 8, just do scalar
    xorpd %xmm0, %xmm0
    xorl %r11d, %r11d
.Ltmp_scalar_loop:
    cmpq %r14, %r11
    jge .Ltmp_store
    movsd (%r15,%r11,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    jmp .Ltmp_scalar_loop

.Ltmp_store:
    movq %r9, %rax
    movsd %xmm0, (%rax,%r12,8)     # tmp[i] = sum
    incq %r12
    jmp .Ltmp_loop

.Ltmp_done:

    # ========== Step 2: y = A^T * tmp ===================================
    # For j in 0..n-1:
    #   sum = 0
    #   for i in 0..m-1:
    #       sum += A[i*n + j] * tmp[i]
    #   y[j] = sum

    xorl %r12d, %r12d              # j = 0
.Ly_loop:
    cmpq %r14, %r12
    jge .Ly_done

    xorpd %xmm0, %xmm0             # accumulator
    xorl %r11d, %r11d              # i = 0
.Ly_inner:
    cmpq %r13, %r11
    jge .Ly_store

    # A[i*n + j]
    movq %r11, %rbx
    imulq %r14, %rbx
    addq %r12, %rbx                # rbx = i*n + j
    movsd (%rdx,%rbx,8), %xmm2     # A[i][j]
    movsd (%r9,%r11,8), %xmm3      # tmp[i]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    jmp .Ly_inner

.Ly_store:
    movq %r8, %rax
    movsd %xmm0, (%rax,%r12,8)     # y[j] = sum
    incq %r12
    jmp .Ly_loop

.Ly_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
