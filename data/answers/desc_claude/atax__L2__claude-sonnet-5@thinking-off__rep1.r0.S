# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Step 1: tmp[i] = sum_j A[i*n+j] * x[j]   for i in 0..m-1
# Step 2: y[j] = 0 for j in 0..n-1
# Step 3: y[j] += A[i*n+j] * tmp[i]  for i in 0..m-1, j in 0..n-1

.globl atax
.text
.p2align 4
atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    movq %r8,  %rbx      # y
    movq %r9,  %rdi      # tmp   (reuse rdi, saved via register args copied above)

    # ---- zero y ----
    xorq %rax, %rax
    movq %r13, %rcx
.zero_y_loop:
    movq $0, (%rbx,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jl .zero_y_loop

    # ---- outer loop over i (rows) ----
    xorq %r8, %r8            # i = 0
.row_loop:
    cmpq %r12, %r8
    jge .done

    # pointer to A row i: A + i*n
    movq %r8, %r9
    imulq %r13, %r9
    leaq (%r14,%r9,8), %r10   # row pointer

    # compute dot = row . x, using AVX
    xorq %rcx, %rcx           # j = 0
    vxorpd %ymm0, %ymm0, %ymm0

    movq %r13, %r11
    andq $-4, %r11             # n rounded down to multiple of 4

.dot_vec_loop:
    cmpq %r11, %rcx
    jge .dot_vec_done
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rcx
    jmp .dot_vec_loop

.dot_vec_done:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, %xmm3   # xmm3 = partial sum (scalar)

.dot_scalar_loop:
    cmpq %r13, %rcx
    jge .dot_scalar_done
    vmovsd (%r10,%rcx,8), %xmm1
    vmovsd (%r15,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rcx
    jmp .dot_scalar_loop

.dot_scalar_done:
    vmovsd %xmm3, (%rdi,%r8,8)   # tmp[i] = dot

    # broadcast tmp[i] to ymm4 for the y update
    vmovsd %xmm3, %xmm4, %xmm4
    vbroadcastsd %xmm3, %ymm4

    # ---- y[j] += A[i*n+j] * tmp[i] for all j ----
    xorq %rcx, %rcx
.y_update_vec_loop:
    cmpq %r11, %rcx
    jge .y_update_vec_done
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .y_update_vec_loop

.y_update_vec_done:
.y_update_scalar_loop:
    cmpq %r13, %rcx
    jge .y_update_scalar_done
    vmovsd (%r10,%rcx,8), %xmm1
    vmovsd (%rbx,%rcx,8), %xmm2
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rcx,8)
    incq %rcx
    jmp .y_update_scalar_loop

.y_update_scalar_done:
    incq %r8
    jmp .row_loop

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
