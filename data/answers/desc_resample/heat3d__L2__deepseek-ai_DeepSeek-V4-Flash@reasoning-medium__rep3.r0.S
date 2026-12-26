    .text
    .globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    movq %r13, %rax
    imulq %rax, %rax
    movq %rax, %r8           # r8 = n^2
    movq %r13, %r9
    subq $2, %r9             # r9 = n-2

    movq %r13, %r10
    shlq $3, %r10            # r10 = n*8
    movq %r8, %r11
    shlq $3, %r11            # r11 = n^2*8

    vbroadcastsd .Lc025(%rip), %ymm7
    vbroadcastsd .Lc0125(%rip), %ymm8

.Ltsteps:
    testq %r12, %r12
    jz .Ldone

    # ---------- first update: B = f(A) ----------
    movq $1, %rbx            # i
.L1_i_loop:
    cmpq %r9, %rbx
    jg .L2_start
    movq $1, %rcx            # j
.L1_j_loop:
    cmpq %r9, %rcx
    jg .L1_i_next
    # compute offset = i*n^2 + j*n
    movq %rbx, %rax
    imulq %r8, %rax
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax
    # src = A + offset, dst = B + offset
    leaq (%r14, %rax), %rsi
    leaq (%r15, %rax), %rdi
    # k loop
    movq $1, %rdx
    addq $8, %rsi            # skip k=0
    addq $8, %rdi
.L1_k_vec:
    leaq 7(%rdx), %rax
    cmpq %r9, %rax
    jg .L1_k_rem
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    movq %rsi, %rax
    addq %r10, %rax
    vmovupd (%rax), %ymm3
    movq %rsi, %rax
    subq %r10, %rax
    vmovupd (%rax), %ymm4
    movq %rsi, %rax
    addq %r11, %rax
    vmovupd (%rax), %ymm5
    movq %rsi, %rax
    subq %r11, %rax
    vmovupd (%rax), %ymm6

    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm5, %ymm1

    vmulpd %ymm7, %ymm0, %ymm0
    vmulpd %ymm8, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $64, %rsi
    addq $64, %rdi
    addq $8, %rdx
    jmp .L1_k_vec

.L1_k_rem:
    cmpq %r9, %rdx
    jg .L1_j_next
    vmovsd .Lc025(%rip), %xmm9
    vmovsd .Lc0125(%rip), %xmm10
    vmovsd (%rsi), %xmm0
    vmovsd 8(%rsi), %xmm1
    vmovsd -8(%rsi), %xmm2
    movq %rsi, %rax
    addq %r10, %rax
    vmovsd (%rax), %xmm3
    movq %rsi, %rax
    subq %r10, %rax
    vmovsd (%rax), %xmm4
    movq %rsi, %rax
    addq %r11, %rax
    vmovsd (%rax), %xmm5
    movq %rsi, %rax
    subq %r11, %rax
    vmovsd (%rax), %xmm6

    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm1, %xmm5, %xmm1

    vmulsd %xmm9, %xmm0, %xmm0
    vmulsd %xmm10, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdi)

    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .L1_k_rem

.L1_j_next:
    incq %rcx
    jmp .L1_j_loop
.L1_i_next:
    incq %rbx
    jmp .L1_i_loop

    # ---------- second update: A = f(B) ----------
.L2_start:
    movq $1, %rbx
.L2_i_loop:
    cmpq %r9, %rbx
    jg .Ltsteps_next
    movq $1, %rcx
.L2_j_loop:
    cmpq %r9, %rcx
    jg .L2_i_next
    movq %rbx, %rax
    imulq %r8, %rax
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax
    # src = B + offset, dst = A + offset
    leaq (%r15, %rax), %rsi
    leaq (%r14, %rax), %rdi
    movq $1, %rdx
    addq $8, %rsi
    addq $8, %rdi
.L2_k_vec:
    leaq 7(%rdx), %rax
    cmpq %r9, %rax
    jg .L2_k_rem
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    movq %rsi, %rax
    addq %r10, %rax
    vmovupd (%rax), %ymm3
    movq %rsi, %rax
    subq %r10, %rax
    vmovupd (%rax), %ymm4
    movq %rsi, %rax
    addq %r11, %rax
    vmovupd (%rax), %ymm5
    movq %rsi, %rax
    subq %r11, %rax
    vmovupd (%rax), %ymm6

    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm5, %ymm1

    vmulpd %ymm7, %ymm0, %ymm0
    vmulpd %ymm8, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $64, %rsi
    addq $64, %rdi
    addq $8, %rdx
    jmp .L2_k_vec

.L2_k_rem:
    cmpq %r9, %rdx
    jg .L2_j_next
    vmovsd .Lc025(%rip), %xmm9
    vmovsd .Lc0125(%rip), %xmm10
    vmovsd (%rsi), %xmm0
    vmovsd 8(%rsi), %xmm1
    vmovsd -8(%rsi), %xmm2
    movq %rsi, %rax
    addq %r10, %rax
    vmovsd (%rax), %xmm3
    movq %rsi, %rax
    subq %r10, %rax
    vmovsd (%rax), %xmm4
    movq %rsi, %rax
    addq %r11, %rax
    vmovsd (%rax), %xmm5
    movq %rsi, %rax
    subq %r11, %rax
    vmovsd (%rax), %xmm6

    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm1, %xmm5, %xmm1

    vmulsd %xmm9, %xmm0, %xmm0
    vmulsd %xmm10, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdi)

    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .L2_k_rem

.L2_j_next:
    incq %rcx
    jmp .L2_j_loop
.L2_i_next:
    incq %rbx
    jmp .L2_i_loop

.Ltsteps_next:
    decq %r12
    jmp .Ltsteps

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.Lc025:
    .double 0.25
    .align 32
.Lc0125:
    .double 0.125
    .text
