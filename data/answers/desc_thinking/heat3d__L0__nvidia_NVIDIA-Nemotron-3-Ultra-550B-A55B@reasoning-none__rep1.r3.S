.section .rodata
.align 32
c125: .double 0.125, 0.125, 0.125, 0.125
c_m2: .double -2.0, -2.0, -2.0, -2.0

.text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    movq    %r12, %r15
    imulq   %r15, %r15          # r15 = n*n (n2)
    movq    %r15, %r8           # r8 = n2

    vbroadcastsd c125(%rip), %ymm14
    vbroadcastsd c_m2(%rip),  %ymm15

.L_tsteps_loop:
    testq   %rbx, %rbx
    jle     .L_end_tsteps

    movq    %r13, %rdi          # src = A
    movq    %r14, %rsi          # dst = B
    call    .L_kernel

    movq    %r14, %rdi          # src = B
    movq    %r13, %rsi          # dst = A
    call    .L_kernel

    decq    %rbx
    jmp     .L_tsteps_loop

.L_end_tsteps:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.align 16
.L_kernel:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # src
    movq    %rsi, %r14          # dst

    xorq    %rax, %rax          # i = 0
.L_i_loop:
    incq    %rax
    cmpq    %r12, %rax
    jge     .L_i_end
    cmpq    $1, %rax
    jl      .L_i_loop
    leaq    -1(%r12), %rcx
    cmpq    %rcx, %rax
    jge     .L_i_loop

    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i * n2

    xorq    %rdx, %rdx          # j = 0
.L_j_loop:
    incq    %rdx
    cmpq    %r12, %rdx
    jge     .L_j_end
    cmpq    $1, %rdx
    jl      .L_j_loop
    leaq    -1(%r12), %rcx
    cmpq    %rcx, %rdx
    jge     .L_j_loop

    movq    %rbx, %rcx
    movq    %rdx, %r9
    imulq   %r12, %r9           # r9 = j*n
    addq    %r9, %rcx           # rcx = base_ij

    movq    $1, %r9             # k = 1
    leaq    -3(%r12), %r10      # limit = n-3 (k <= n-2)
.L_k_vec_loop:
    cmpq    %r10, %r9
    jg      .L_k_scalar_pre

    leaq    (%rcx,%r9,8), %r11
    addq    %r13, %r11

    vmovupd (%r11), %ymm0
    vmovupd 8(%r11), %ymm1
    vmovupd -8(%r11), %ymm2

    leaq    (%r11,%r12,8), %r11
    vmovupd (%r11), %ymm3

    leaq    -16(%r11,%r12,8), %r11
    vmovupd (%r11), %ymm4

    leaq    (%r11,%r8,8), %r11
    vmovupd (%r11), %ymm5

    leaq    -16(%r11,%r8,8), %r11
    vmovupd (%r11), %ymm6

    vmulpd  %ymm14, %ymm0, %ymm7
    vfmadd231pd %ymm15, %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1

    vfmadd231pd %ymm15, %ymm0, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3

    vfmadd231pd %ymm15, %ymm0, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5

    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm1, %ymm1

    leaq    (%rcx,%r9,8), %r11
    addq    %r14, %r11
    vmovupd %ymm1, (%r11)

    addq    $4, %r9
    jmp     .L_k_vec_loop

.L_k_scalar_pre:
    cmpq    %r12, %r9
    jge     .L_j_loop
    leaq    -1(%r12), %r10
    cmpq    %r10, %r9
    jge     .L_j_loop

.L_k_scalar_loop:
    movq    %rcx, %r11
    addq    %r9, %r11
    salq    $3, %r11

    movsd   (%r13,%r11), %xmm0
    movsd   8(%r13,%r11), %xmm1
    movsd   -8(%r13,%r11), %xmm2

    leaq    (%r11,%r12,8), %rax
    movsd   (%r13,%rax), %xmm3
    leaq    -8(%r11,%r12,8), %rax
    movsd   (%r13,%rax), %xmm4

    leaq    (%r11,%r8,8), %rax
    movsd   (%r13,%rax), %xmm5
    leaq    -8(%r11,%r8,8), %rax
    movsd   (%r13,%rax), %xmm6

    mulsd   c125(%rip), %xmm0
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    mulsd   c125(%rip), %xmm1

    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    mulsd   c125(%rip), %xmm3

    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    addsd   %xmm6, %xmm5
    mulsd   c125(%rip), %xmm5

    addsd   %xmm1, %xmm3
    addsd   %xmm5, %xmm3
    addsd   %xmm0, %xmm3

    movsd   %xmm3, (%r14,%r11)

    incq    %r9
    cmpq    %r12, %r9
    jl      .L_k_scalar_loop
    jmp     .L_j_loop

.L_j_end:
    jmp     .L_i_loop

.L_i_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
