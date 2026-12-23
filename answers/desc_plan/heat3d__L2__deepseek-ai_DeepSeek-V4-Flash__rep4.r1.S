.globl heat3d
.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B

    # compute strides
    movq %r12, %r15
    shlq $3, %r15            # row_stride = n*8
    movq %r12, %rax
    imulq %r12, %rax         # n*n
    shlq $3, %rax            # plane_stride = n*n*8
    movq %rax, %r12          # r12 = plane_stride (we'll use r15 for row_stride)

    # constants
    movsd .Lc_0125(%rip), %xmm8    # 0.125
    movsd .Lc_2(%rip), %xmm9       # 2.0
    vbroadcastsd %xmm8, %ymm8      # 8 copies of 0.125
    vbroadcastsd %xmm9, %ymm9      # 8 copies of 2.0

    # loop over tsteps
.Ltime_loop:
    testq %rbx, %rbx
    jz .Ldone

    # A -> B
    movq $1, %r8               # i
.Li_loop_AB:
    movq %r12, %rax
    imulq %r8, %rax            # i*plane_stride
    movq %r13, %r9
    addq %rax, %r9             # &A[i][0][0]
    movq %r14, %r10
    addq %rax, %r10            # &B[i][0][0]

    movq $1, %r11              # j
.Lj_loop_AB:
    # base for this (i,j)
    movq %r15, %rax
    imulq %r11, %rax
    movq %r9, %rsi             # ptr_center_A
    addq %rax, %rsi
    movq %r10, %rdi            # ptr_center_B
    addq %rax, %rdi

    # compute pointers for stencil
    movq %rsi, %rsi_prev_k
    subq $8, %rsi_prev_k       # ptr_prev_k = center - 8
    movq %rsi, %rsi_next_k
    addq $8, %rsi_next_k       # ptr_next_k = center + 8
    movq %rsi, %rsi_prev_i
    subq %r12, %rsi_prev_i     # ptr_prev_i = center - plane_stride
    movq %rsi, %rsi_next_i
    addq %r12, %rsi_next_i     # ptr_next_i = center + plane_stride
    movq %rsi, %rsi_prev_j
    subq %r15, %rsi_prev_j     # ptr_prev_j = center - row_stride
    movq %rsi, %rsi_next_j
    addq %r15, %rsi_next_j     # ptr_next_j = center + row_stride

    # L = n-2
    movq %r12, %rax
    shrq $3, %rax              # divide plane_stride by 8 to get n*n
    movq %rax, %rcx
    movq %r12, %rdx
    shrq $3, %rdx              # n*n
    # n = sqrt(n*n), but we don't have sqrt; instead compute n from row_stride
    movq %r15, %rcx
    shrq $3, %rcx              # n = row_stride/8

    # vector loop: process 4 at a time
    movq $1, %r8
    movq %rcx, %rdx
    subq $2, %rdx              # L = n-2
    movq %rdx, %r9_k_count     # r9_k_count = L
    movq %rdx, %r10
    sarq $2, %r10              # vector count = L/4
    jz .Lscalar_rem_AB

.Lvector_loop_AB:
    # load 4 doubles from each
    vmovupd (%rsi_prev_k), %ymm0   # prev_k
    vmovupd (%rsi_next_k), %ymm1   # next_k
    vmovupd (%rsi_prev_i), %ymm2   # prev_i
    vmovupd (%rsi_next_i), %ymm3   # next_i
    vmovupd (%rsi_prev_j), %ymm4   # prev_j
    vmovupd (%rsi_next_j), %ymm5   # next_j
    vmovupd (%rsi), %ymm6          # center

    # D_i = next_i + prev_i - 2*center
    vaddpd %ymm2, %ymm3, %ymm7   # next_i + prev_i
    vsubpd %ymm6, %ymm7, %ymm7   # (next_i+prev_i) - center
    vsubpd %ymm6, %ymm7, %ymm7   # - 2*center

    # D_j = next_j + prev_j - 2*center
    vaddpd %ymm4, %ymm5, %ymm2   # next_j + prev_j
    vsubpd %ymm6, %ymm2, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2

    # D_k = next_k + prev_k - 2*center
    vaddpd %ymm0, %ymm1, %ymm3   # next_k + prev_k
    vsubpd %ymm6, %ymm3, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3

    # sum = D_i + D_j + D_k
    vaddpd %ymm2, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7

    # scale by 0.125
    vmulpd %ymm8, %ymm7, %ymm7

    # B = A + scaled
    vaddpd %ymm6, %ymm7, %ymm7

    # store to B
    vmovupd %ymm7, (%rdi)

    # increment all pointers by 32
    addq $32, %rsi
    addq $32, %rsi_prev_k
    addq $32, %rsi_next_k
    addq $32, %rsi_prev_i
    addq $32, %rsi_next_i
    addq $32, %rsi_prev_j
    addq $32, %rsi_next_j
    addq $32, %rdi

    decq %r10
    jnz .Lvector_loop_AB

.Lscalar_rem_AB:
    # scalar loop for leftover k (0..3)
    movq %r9_k_count, %r10
    andq $3, %r10
    jz .Lnext_j_AB
.Lscalar_loop_AB:
    movsd (%rsi), %xmm0       # center
    movsd -8(%rsi), %xmm1     # prev_k
    movsd 8(%rsi), %xmm2      # next_k
    movsd (%rsi_prev_i), %xmm3
    movsd (%rsi_next_i), %xmm4
    movsd (%rsi_prev_j), %xmm5
    movsd (%rsi_next_j), %xmm6

    # D_i = next_i + prev_i - 2*center
    addsd %xmm3, %xmm4
    subsd %xmm0, %xmm4
    subsd %xmm0, %xmm4
    # D_j = next_j + prev_j - 2*center
    addsd %xmm5, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6
    # D_k = next_k + prev_k - 2*center
    addsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2

    addsd %xmm4, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm8, %xmm6       # scale by 0.125
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rdi)      # store to B

    addq $8, %rsi
    addq $8, %rsi_prev_k
    addq $8, %rsi_next_k
    addq $8, %rsi_prev_i
    addq $8, %rsi_next_i
    addq $8, %rsi_prev_j
    addq $8, %rsi_next_j
    addq $8, %rdi
    decq %r10
    jnz .Lscalar_loop_AB

.Lnext_j_AB:
    incq %r11
    cmpq %r12, %r11           # compare j with plane_stride? no, we need n
    # n is stored in rcx (from earlier computation), but we clobbered it. Let's compute n from row_stride
    movq %r15, %rax
    shrq $3, %rax             # n = row_stride/8
    cmpq %rax, %r11
    jl .Lj_loop_AB

    incq %r8                  # i++
    movq %r15, %rax
    shrq $3, %rax             # n
    cmpq %rax, %r8
    jl .Li_loop_AB

    # B -> A (swap A and B)
    movq $1, %r8
.Li_loop_BA:
    movq %r12, %rax
    imulq %r8, %rax
    movq %r14, %r9
    addq %rax, %r9            # &B[i][0][0]
    movq %r13, %r10
    addq %rax, %r10           # &A[i][0][0]

    movq $1, %r11
.Lj_loop_BA:
    movq %r15, %rax
    imulq %r11, %rax
    movq %r9, %rsi            # ptr_center_B
    addq %rax, %rsi
    movq %r10, %rdi           # ptr_center_A
    addq %rax, %rdi

    # compute pointers for stencil
    movq %rsi, %rsi_prev_k
    subq $8, %rsi_prev_k
    movq %rsi, %rsi_next_k
    addq $8, %rsi_next_k
    movq %rsi, %rsi_prev_i
    subq %r12, %rsi_prev_i
    movq %rsi, %rsi_next_i
    addq %r12, %rsi_next_i
    movq %rsi, %rsi_prev_j
    subq %r15, %rsi_prev_j
    movq %rsi, %rsi_next_j
    addq %r15, %rsi_next_j

    # L = n-2
    movq %r15, %rcx
    shrq $3, %rcx              # n
    subq $2, %rcx              # L = n-2
    movq %rcx, %r9_k_count
    movq %rcx, %r10
    sarq $2, %r10              # vector count
    jz .Lscalar_rem_BA

.Lvector_loop_BA:
    vmovupd (%rsi_prev_k), %ymm0
    vmovupd (%rsi_next_k), %ymm1
    vmovupd (%rsi_prev_i), %ymm2
    vmovupd (%rsi_next_i), %ymm3
    vmovupd (%rsi_prev_j), %ymm4
    vmovupd (%rsi_next_j), %ymm5
    vmovupd (%rsi), %ymm6

    vaddpd %ymm2, %ymm3, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7

    vaddpd %ymm4, %ymm5, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2

    vaddpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3

    vaddpd %ymm2, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    vmovupd %ymm7, (%rdi)     # store to A

    addq $32, %rsi
    addq $32, %rsi_prev_k
    addq $32, %rsi_next_k
    addq $32, %rsi_prev_i
    addq $32, %rsi_next_i
    addq $32, %rsi_prev_j
    addq $32, %rsi_next_j
    addq $32, %rdi

    decq %r10
    jnz .Lvector_loop_BA

.Lscalar_rem_BA:
    movq %r9_k_count, %r10
    andq $3, %r10
    jz .Lnext_j_BA
.Lscalar_loop_BA:
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%rsi_prev_i), %xmm3
    movsd (%rsi_next_i), %xmm4
    movsd (%rsi_prev_j), %xmm5
    movsd (%rsi_next_j), %xmm6

    addsd %xmm3, %xmm4
    subsd %xmm0, %xmm4
    subsd %xmm0, %xmm4
    addsd %xmm5, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6
    addsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2

    addsd %xmm4, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm8, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rdi)      # store to A

    addq $8, %rsi
    addq $8, %rsi_prev_k
    addq $8, %rsi_next_k
    addq $8, %rsi_prev_i
    addq $8, %rsi_next_i
    addq $8, %rsi_prev_j
    addq $8, %rsi_next_j
    addq $8, %rdi
    decq %r10
    jnz .Lscalar_loop_BA

.Lnext_j_BA:
    incq %r11
    movq %r15, %rax
    shrq $3, %rax             # n
    cmpq %rax, %r11
    jl .Lj_loop_BA

    incq %r8
    movq %r15, %rax
    shrq $3, %rax             # n
    cmpq %rax, %r8
    jl .Li_loop_BA

    decq %rbx                 # tsteps--
    jmp .Ltime_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.Lc_0125: .double 0.125
.Lc_2: .double 2.0
