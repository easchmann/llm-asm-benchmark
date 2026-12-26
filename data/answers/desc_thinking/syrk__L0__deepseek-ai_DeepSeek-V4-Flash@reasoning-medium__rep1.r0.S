.text
.globl syrk
.type syrk, @function
syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)          # store alpha
    movsd %xmm1, 8(%rsp)          # store beta

    movq %rdi, %r12               # n
    movq %rsi, %r13               # m
    movq %rcx, %r14               # C
    movq %r8, %r15                # A

    xorq %r8, %r8                 # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Lend_i

    # i_m = i * m
    movq %r8, %rax
    imulq %r13, %rax
    movq %rax, %r10               # r10 = i_m

    # C_row = C + i * n
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r11      # r11 = &C[i][0]

    xorq %r9, %r9                 # j = 0
.Lj_loop:
    cmpq %r8, %r9                 # if j > i
    jg .Lend_j

    # j_m = j * m
    movq %r9, %rax
    imulq %r13, %rax

    # A_i_ptr = A + i_m * 8
    leaq (%r15,%r10,8), %rsi
    # A_j_ptr = A + j_m * 8
    leaq (%r15,%rax,8), %rdi

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    pxor %xmm1, %xmm1             # scalar accumulator = 0

    xorq %rcx, %rcx               # k = 0
.Lk_loop_4:
    movq %r13, %rdx
    subq %rcx, %rdx
    cmpq $4, %rdx
    jl .Lk_loop_1                # fewer than 4 remaining

    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rcx
    addq $32, %rsi
    addq $32, %rdi
    jmp .Lk_loop_4

.Lk_loop_1:                       # scalar remainder loop
    cmpq %r13, %rcx
    jge .Lk_done
    vmovsd (%rsi), %xmm2
    vmovsd (%rdi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    addq $8, %rsi
    addq $8, %rdi
    jmp .Lk_loop_1

.Lk_done:
    # reduce ymm0 to a scalar and add to xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0   # xmm0 = dot product

    # scale by alpha
    movsd 0(%rsp), %xmm2
    vmulsd %xmm2, %xmm0, %xmm0   # xmm0 = alpha * dot

    # load beta and C[i][j], then combine
    movsd 8(%rsp), %xmm2
    vmovsd (%r11,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3   # beta * C[i][j]
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp .Lj_loop

.Lend_j:
    incq %r8
    jmp .Li_loop

.Lend_i:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
.size syrk, .-syrk
