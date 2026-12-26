    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)

mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15            # r15 = n
    movq %r9, %r12             # r12 = A row pointer
    shlq $3, %rdi              # rdi = n * 8
    movq %rdi, %r13            # r13 = row stride in bytes
    xorl %r14d, %r14d          # r14 = row index r = 0

.Louter:
    cmpq %r15, %r14
    jge .Ldone

    # ---- Compute s1 = dot(row_r, y_1) ----
    movq %r12, %r11            # r11 = A_row
    movq %rcx, %rbx            # rbx = y_1 pointer
    xorl %r10d, %r10d          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0

    movq %r15, %rax
    subq $4, %rax
    js .Ldot_tail_start
    movq %rax, %r9

.Ldot_vec:
    cmpq %r9, %r10
    jg .Ldot_vec_done
    vmovupd (%r11), %ymm1
    vmovupd (%rbx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r11
    addq $32, %rbx
    addq $4, %r10
    jmp .Ldot_vec

.Ldot_vec_done:
    # Horizontal sum of the four partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_tail_start:
    cmpq %r15, %r10
    jge .Ldot_tail_done
.Ldot_tail:
    vmovsd (%r11), %xmm1
    vmovsd (%rbx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %r11
    addq $8, %rbx
    addq $1, %r10
    cmpq %r15, %r10
    jl .Ldot_tail
.Ldot_tail_done:

    # x1[r] += s1
    movq %r14, %rax
    shlq $3, %rax
    movq %rsi, %rdi
    addq %rax, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)

    # ---- Update x2 += y_2[r] * row_r^T ----
    movq %r8, %rax
    movq %r14, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    vmovsd (%rax), %xmm6
    vbroadcastsd %xmm6, %ymm7

    movq %r12, %r11
    movq %rdx, %rbx
    xorl %r10d, %r10d

    movq %r15, %rax
    subq $4, %rax
    js .Lx2_tail_start
    movq %rax, %r9

.Lx2_vec:
    cmpq %r9, %r10
    jg .Lx2_vec_done
    vmovupd (%r11), %ymm1
    vmovupd (%rbx), %ymm2
    vmulpd %ymm7, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx)
    addq $32, %r11
    addq $32, %rbx
    addq $4, %r10
    jmp .Lx2_vec

.Lx2_vec_done:
.Lx2_tail_start:
    cmpq %r15, %r10
    jge .Lx2_tail_done
.Lx2_tail:
    vmovsd (%r11), %xmm1
    vmulsd %xmm6, %xmm1, %xmm1
    vmovsd (%rbx), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx)
    addq $8, %r11
    addq $8, %rbx
    addq $1, %r10
    cmpq %r15, %r10
    jl .Lx2_tail
.Lx2_tail_done:

    # Next row
    addq $1, %r14
    addq %r13, %r12
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mvt, .-mvt
