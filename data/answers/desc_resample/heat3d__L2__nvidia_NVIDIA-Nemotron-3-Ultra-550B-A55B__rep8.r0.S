.section .rodata
.align 32
c_0_25:
    .double 0.25
c_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %rbx            # rbx = n
    movq    %rdi, %r12            # r12 = tsteps
    movq    %rdx, %r13            # r13 = A
    movq    %rcx, %r14            # r14 = B

    # Compute strides in bytes
    movq    %rbx, %rbp
    imulq   %rbx, %rbp            # rbp = n*n
    shlq    $3, %rbx              # rbx = n*8
    shlq    $3, %rbp              # rbp = n*n*8

    # n_minus_2 = n - 2
    movq    %rbx, %r10
    shrq    $3, %r10              # r10 = n
    subq    $2, %r10              # r10 = n-2

    # n_vec = (n-2) / 4
    movq    %r10, %r15
    shrq    $2, %r15              # r15 = n_vec

    # Load constants into ymm14 (0.25) and ymm15 (0.125)
    vbroadcastsd c_0_25(%rip), %ymm14
    vbroadcastsd c_0_125(%rip), %ymm15

.L_tstep_loop:
    # ============================================================
    # Half-step 1: update B from A  (src = r13, dst = r14)
    # ============================================================
    movq    $1, %r8               # i = 1
10:
    movq    %r8, %r11
    imulq   %rbp, %r11            # r11 = i * n_sq*8
    movq    $1, %r9               # j = 1
20:
    movq    %r9, %rax
    imulq   %rbx, %rax            # rax = j * n*8
    leaq    (%r13,%r11,%rax), %rsi    # rsi = base_src (A)
    leaq    (%r14,%r11,%rax), %rdi    # rdi = base_dst (B)

    xorq    %rax, %rax            # k_vec = 0
30:
    leaq    8(%rsi,%rax,32), %rdx     # src address
    leaq    8(%rdi,%rax,32), %rcx     # dst address

    vmovupd (%rdx), %ymm0
    vmovupd -%rbp(%rdx), %ymm1        # i-1
    vmovupd %rbp(%rdx), %ymm2         # i+1
    vmovupd -%rbx(%rdx), %ymm3        # j-1
    vmovupd %rbx(%rdx), %ymm4         # j+1
    vmovupd -8(%rdx), %ymm5           # k-1
    vmovupd 8(%rdx), %ymm6            # k+1

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1       # ymm1 = sum of 6 neighbors

    vmulpd  %ymm15, %ymm1, %ymm1      # *0.125
    vmulpd  %ymm14, %ymm0, %ymm0      # *0.25
    vaddpd  %ymm1, %ymm0, %ymm0       # result

    vmovupd %ymm0, (%rcx)

    incq    %rax
    cmpq    %r15, %rax
    jl      30b

    # Scalar remainder
    movq    %r15, %rdx
    shlq    $2, %rdx                  # rdx = 4 * n_vec
    movq    %r10, %rcx
    subq    %rdx, %rcx                # rcx = n_rem
    testq   %rcx, %rcx
    jz      40f

    # Recompute base pointers for scalar loop
    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r13,%r11,%rax), %rsi
    leaq    (%r14,%r11,%rax), %rdi
    leaq    8(%rsi,%r15,32), %rsi
    leaq    8(%rdi,%r15,32), %rdi

40:
    vmovsd  (%rsi), %xmm0
    vmovsd  -%rbp(%rsi), %xmm1
    vmovsd  %rbp(%rsi), %xmm2
    vmovsd  -%rbx(%rsi), %xmm3
    vmovsd  %rbx(%rsi), %xmm4
    vmovsd  -8(%rsi), %xmm5
    vmovsd  8(%rsi), %xmm6

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     40b

40:                                 # end of scalar remainder
    incq    %r9
    cmpq    %r10, %r9
    jl      20b

    incq    %r8
    cmpq    %r10, %r8
    jl      10b

    # ============================================================
    # Half-step 2: update A from B  (src = r14, dst = r13)
    # ============================================================
    movq    $1, %r8
50:
    movq    %r8, %r11
    imulq   %rbp, %r11
    movq    $1, %r9
60:
    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%r11,%rax), %rsi    # base_src (B)
    leaq    (%r13,%r11,%rax), %rdi    # base_dst (A)

    xorq    %rax, %rax
70:
    leaq    8(%rsi,%rax,32), %rdx
    leaq    8(%rdi,%rax,32), %rcx

    vmovupd (%rdx), %ymm0
    vmovupd -%rbp(%rdx), %ymm1
    vmovupd %rbp(%rdx), %ymm2
    vmovupd -%rbx(%rdx), %ymm3
    vmovupd %rbx(%rdx), %ymm4
    vmovupd -8(%rdx), %ymm5
    vmovupd 8(%rdx), %ymm6

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx)

    incq    %rax
    cmpq    %r15, %rax
    jl      70b

    movq    %r15, %rdx
    shlq    $2, %rdx
    movq    %r10, %rcx
    subq    %rdx, %rcx
    testq   %rcx, %rcx
    jz      80f

    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%r11,%rax), %rsi
    leaq    (%r13,%r11,%rax), %rdi
    leaq    8(%rsi,%r15,32), %rsi
    leaq    8(%rdi,%r15,32), %rdi

80:
    vmovsd  (%rsi), %xmm0
    vmovsd  -%rbp(%rsi), %xmm1
    vmovsd  %rbp(%rsi), %xmm2
    vmovsd  -%rbx(%rsi), %xmm3
    vmovsd  %rbx(%rsi), %xmm4
    vmovsd  -8(%rsi), %xmm5
    vmovsd  8(%rsi), %xmm6

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     80b

80:
    incq    %r9
    cmpq    %r10, %r9
    jl      60b

    incq    %r8
    cmpq    %r10, %r8
    jl      50b

    # Next time step
    decq    %r12
    jnz     .L_tstep_loop

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
