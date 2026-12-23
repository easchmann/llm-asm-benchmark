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
    movq %rax, %r12          # r12 = plane_stride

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
    # prev_k: rsi - 8, next_k: rsi + 8
    # prev_i: rsi - plane_stride, next_i: rsi + plane_stride
    # prev_j: rsi - row_stride, next_j: rsi + row_stride
    movq %rsi, %rax
    subq $8, %rax              # ptr_prev_k = center - 8
    movq %rax, %rcx
    movq %rsi, %rax
    addq $8, %rax              # ptr_next_k = center + 8
    movq %rax, %rdx
    movq %rsi, %rax
    subq %r12, %rax            # ptr_prev_i
    movq %rax, %r9             # reuse r9 (was base A, but we no longer need it here)
    movq %rsi, %rax
    addq %r12, %rax            # ptr_next_i
    movq %rax, %r10            # reuse r10
    movq %rsi, %rax
    subq %r15, %rax            # ptr_prev_j
    movq %rax, %r11            # reuse r11
    movq %rsi, %rax
    addq %r15, %rax            # ptr_next_j
    movq %rax, %r12            # reuse r12 (plane_stride no longer needed for this row)

    # L = n-2
    movq %r15, %rax
    shrq $3, %rax              # n = row_stride/8
    subq $2, %rax              # L = n-2
    movq %rax, %r8             # r8 = L (use r8 as k count)

    # vector loop: process 4 at a time
    movq %rax, %rdx
    sarq $2, %rdx              # vector count = L/4
    jz .Lscalar_rem_AB

.Lvector_loop_AB:
    vmovupd (%rcx), %ymm0      # prev_k
    vmovupd (%rdx), %ymm1      # next_k
    vmovupd (%r9), %ymm2       # prev_i
    vmovupd (%r10), %ymm3      # next_i
    vmovupd (%r11), %ymm4      # prev_j
    vmovupd (%r12), %ymm5      # next_j
    vmovupd (%rsi), %ymm6      # center

    # D_i = next_i + prev_i - 2*center
    vaddpd %ymm2, %ymm3, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7

    # D_j = next_j + prev_j - 2*center
    vaddpd %ymm4, %ymm5, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2

    # D_k = next_k + prev_k - 2*center
    vaddpd %ymm0, %ymm1, %ymm3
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
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    addq $32, %r12
    addq $32, %rdi

    decq %rdx
    jnz .Lvector_loop_AB

.Lscalar_rem_AB:
    movq %r8, %r10
    andq $3, %r10
    jz .Lnext_j_AB
.Lscalar_loop_AB:
    movsd (%rsi), %xmm0       # center
    movsd -8(%rsi), %xmm1     # prev_k
    movsd 8(%rsi), %xmm2      # next_k
    movsd (%r9), %xmm3        # prev_i
    movsd (%r10), %xmm4       # next_i
    movsd (%r11), %xmm5       # prev_j
    movsd (%r12), %xmm6       # next_j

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
    movsd %xmm6, (%rdi)

    addq $8, %rsi
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    addq $8, %r12
    addq $8, %rdi
    decq %r10
    jnz .Lscalar_loop_AB

.Lnext_j_AB:
    incq %r11
    movq %r15, %rax
    shrq $3, %rax             # n
    cmpq %rax, %r11
    jl .Lj_loop_AB

    incq %r8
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

    # compute pointers
    movq %rsi, %rax
    subq $8, %rax
    movq %rax, %rcx
    movq %rsi, %rax
    addq $8, %rax
    movq %rax, %rdx
    movq %rsi, %rax
    subq %r12, %rax
    movq %rax, %r9
    movq %rsi, %rax
    addq %r12, %rax
    movq %rax, %r10
    movq %rsi, %rax
    subq %r15, %rax
    movq %rax, %r11
    movq %rsi, %rax
    addq %r15, %rax
    movq %rax, %r12

    # L = n-2
    movq %r15, %rax
    shrq $3, %rax
    subq $2, %rax
    movq %rax, %r8

    movq %rax, %rdx
    sarq $2, %rdx
    jz .Lscalar_rem_BA

.Lvector_loop_BA:
    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%r9), %ymm2
    vmovupd (%r10), %ymm3
    vmovupd (%r11), %ymm4
    vmovupd (%r12), %ymm5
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

    vmovupd %ymm7, (%rdi)

    addq $32, %rsi
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    addq $32, %r12
    addq $32, %rdi

    decq %rdx
    jnz .Lvector_loop_BA

.Lscalar_rem_BA:
    movq %r8, %r10
    andq $3, %r10
    jz .Lnext_j_BA
.Lscalar_loop_BA:
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%r9), %xmm3
    movsd (%r10), %xmm4
    movsd (%r11), %xmm5
    movsd (%r12), %xmm6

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
    movsd %xmm6, (%rdi)

    addq $8, %rsi
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    addq $8, %r12
    addq $8, %rdi
    decq %r10
    jnz .Lscalar_loop_BA

.Lnext_j_BA:
    incq %r11
    movq %r15, %rax
    shrq $3, %rax
    cmpq %rax, %r11
    jl .Lj_loop_BA

    incq %r8
    movq %r15, %rax
    shrq $3, %rax
    cmpq %rax, %r8
    jl .Li_loop_BA

    decq %rbx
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
