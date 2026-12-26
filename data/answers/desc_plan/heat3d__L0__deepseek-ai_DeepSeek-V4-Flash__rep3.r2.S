    .text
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

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %rbx          # rbx = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    # Compute strides
    movq    %rbx, %rax          # rax = n
    imulq   %rbx, %rax          # rax = n * n
    shlq    $3, %rax            # rax = n * n * 8  (i stride)
    movq    %rax, %r10          # r10 = stride_i

    movq    %rbx, %rax          # rax = n
    shlq    $3, %rax            # rax = n * 8      (j stride)
    movq    %rax, %r11          # r11 = stride_j

    # Loop over timesteps
.Ltstep:
    testq   %r12, %r12
    jz      .Ldone

    # ---------- First set: compute B from A ----------
    # i-loop: i = 1 .. n-2
    movq    $1, %r15            # i = 1
.Li_loop1:
    movq    %rbx, %rax
    subq    $1, %rax            # n-1
    cmpq    %rax, %r15
    jge     .Lend_i_loop1

    # j-loop: j = 1 .. n-2
    movq    $1, %rbp            # j = 1
.Lj_loop1:
    movq    %rbx, %rax
    subq    $1, %rax            # n-1
    cmpq    %rax, %rbp
    jge     .Lend_j_loop1

    # Compute base pointers for this (i,j)
    # offset = (i*n + j)*n + 1, then *8
    movq    %r15, %rcx          # rcx = i
    imulq   %rbx, %rcx          # rcx = i*n
    addq    %rbp, %rcx          # rcx = i*n + j
    imulq   %rbx, %rcx          # rcx = (i*n+j)*n
    addq    $1, %rcx            # rcx = (i*n+j)*n + 1
    shlq    $3, %rcx            # byte offset

    movq    %r13, %r8           # r8 = A base
    addq    %rcx, %r8           # r8 = A + offset
    movq    %r14, %r9           # r9 = B base
    addq    %rcx, %r9           # r9 = B + offset

    # Number of interior k: n-2
    movq    %rbx, %rax
    subq    $2, %rax            # n-2
    cmpq    $0, %rax
    jle     .Lend_j_loop1       # safety (n>=3 so should not happen)

    # Vector loop: process 4 doubles at a time
    movq    %rax, %rdi          # rdi = k_count
    shrq    $2, %rdi            # number of full vector iterations
    jz      .Lscalar_setup1     # if zero, go scalar

    # Load constants
    movq    $0x3FC0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = 0.125

    movq    $0x4000000000000000, %rax   # 2.0
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = 2.0

    # Save vector iteration count for remainder calculation
    movq    %rdi, %rsi          # rsi = vec_count

    # Vector loop counter
    xorl    %ecx, %ecx

.Lvec_loop1:
    cmpq    %rdi, %rcx
    jge     .Lvec_done1

    vmovupd (%r8), %ymm2        # center
    vmovupd (%r8,%r10), %ymm3   # i+1
    movq    %r10, %rax
    negq    %rax
    vmovupd (%r8,%rax), %ymm4   # i-1
    vmovupd (%r8,%r11), %ymm5   # j+1
    movq    %r11, %rax
    negq    %rax
    vmovupd (%r8,%rax), %ymm6   # j-1
    vmovupd 8(%r8), %ymm7       # k+1
    vmovupd -8(%r8), %ymm8      # k-1

    # Compute: 0.125 * (i+1 - 2*center + i-1)
    vaddpd  %ymm3, %ymm4, %ymm9    # i+1 + i-1
    vmulpd  %ymm1, %ymm2, %ymm10   # 2*center
    vsubpd  %ymm10, %ymm9, %ymm9   # i+1 + i-1 - 2*center
    vmulpd  %ymm0, %ymm9, %ymm9    # *0.125

    # j term
    vaddpd  %ymm5, %ymm6, %ymm10   # j+1 + j-1
    vmulpd  %ymm1, %ymm2, %ymm11   # 2*center
    vsubpd  %ymm11, %ymm10, %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10

    # k term
    vaddpd  %ymm7, %ymm8, %ymm11   # k+1 + k-1
    vmulpd  %ymm1, %ymm2, %ymm12   # 2*center
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  %ymm0, %ymm11, %ymm11

    # Sum and add center
    vaddpd  %ymm9, %ymm10, %ymm13
    vaddpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm2, %ymm13, %ymm13

    vmovupd %ymm13, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    incq    %rcx
    jmp     .Lvec_loop1

.Lvec_done1:
    # Compute remaining scalar count
    movq    %rax, %rcx          # rcx = total k_count
    shlq    $2, %rsi            # rsi = 4 * vec_count
    subq    %rsi, %rcx          # rcx = remaining k's
    jmp     .Lscalar_loop1

.Lscalar_setup1:
    movq    %rax, %rcx          # rcx = k_count (all to do scalar)

.Lscalar_loop1:
    testq   %rcx, %rcx
    jz      .Lend_k1

.Lscalar_one1:
    movsd   (%r8), %xmm0        # center
    movsd   (%r8,%r10), %xmm1   # i+1
    movq    %r10, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm2   # i-1
    movsd   (%r8,%r11), %xmm3   # j+1
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4   # j-1
    movsd   8(%r8), %xmm5       # k+1
    movsd   -8(%r8), %xmm6      # k-1

    # i term
    addsd   %xmm1, %xmm2        # i+1 + i-1
    movsd   (%r8), %xmm0        # center
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm2
    mulsd   .Lone_eighth(%rip), %xmm2

    # j term
    movsd   (%r8,%r11), %xmm3
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm4
    mulsd   .Lone_eighth(%rip), %xmm4

    # k term
    movsd   8(%r8), %xmm5
    movsd   -8(%r8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm6
    mulsd   .Lone_eighth(%rip), %xmm6

    # Sum
    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4
    addsd   (%r8), %xmm4

    movsd   %xmm4, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_one1

.Lend_k1:
    incq    %rbp
    jmp     .Lj_loop1

.Lend_j_loop1:
    incq    %r15
    jmp     .Li_loop1

.Lend_i_loop1:

    # ---------- Second set: compute A from B ----------
    movq    $1, %r15            # i = 1
.Li_loop2:
    movq    %rbx, %rax
    subq    $1, %rax
    cmpq    %rax, %r15
    jge     .Lend_i_loop2

    movq    $1, %rbp            # j = 1
.Lj_loop2:
    movq    %rbx, %rax
    subq    $1, %rax
    cmpq    %rax, %rbp
    jge     .Lend_j_loop2

    # Compute base pointers (read from B, write to A)
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    addq    %rbp, %rcx
    imulq   %rbx, %rcx
    addq    $1, %rcx
    shlq    $3, %rcx

    movq    %r14, %r8           # read from B
    addq    %rcx, %r8
    movq    %r13, %r9           # write to A
    addq    %rcx, %r9

    movq    %rbx, %rax
    subq    $2, %rax
    cmpq    $0, %rax
    jle     .Lend_j_loop2

    # Vector loop
    movq    %rax, %rdi
    shrq    $2, %rdi
    jz      .Lscalar_setup2

    # Load constants
    movq    $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq    $0x4000000000000000, %rax
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %rdi, %rsi

    xorl    %ecx, %ecx

.Lvec_loop2:
    cmpq    %rdi, %rcx
    jge     .Lvec_done2

    vmovupd (%r8), %ymm2        # center
    vmovupd (%r8,%r10), %ymm3   # i+1
    movq    %r10, %rax
    negq    %rax
    vmovupd (%r8,%rax), %ymm4   # i-1
    vmovupd (%r8,%r11), %ymm5   # j+1
    movq    %r11, %rax
    negq    %rax
    vmovupd (%r8,%rax), %ymm6   # j-1
    vmovupd 8(%r8), %ymm7       # k+1
    vmovupd -8(%r8), %ymm8      # k-1

    vaddpd  %ymm3, %ymm4, %ymm9
    vmulpd  %ymm1, %ymm2, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9
    vmulpd  %ymm0, %ymm9, %ymm9

    vaddpd  %ymm5, %ymm6, %ymm10
    vmulpd  %ymm1, %ymm2, %ymm11
    vsubpd  %ymm11, %ymm10, %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10

    vaddpd  %ymm7, %ymm8, %ymm11
    vmulpd  %ymm1, %ymm2, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  %ymm0, %ymm11, %ymm11

    vaddpd  %ymm9, %ymm10, %ymm13
    vaddpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm2, %ymm13, %ymm13

    vmovupd %ymm13, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    incq    %rcx
    jmp     .Lvec_loop2

.Lvec_done2:
    movq    %rax, %rcx
    shlq    $2, %rsi
    subq    %rsi, %rcx
    jmp     .Lscalar_loop2

.Lscalar_setup2:
    movq    %rax, %rcx

.Lscalar_loop2:
    testq   %rcx, %rcx
    jz      .Lend_k2

.Lscalar_one2:
    movsd   (%r8), %xmm0
    movsd   (%r8,%r10), %xmm1
    movq    %r10, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm2
    movsd   (%r8,%r11), %xmm3
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4
    movsd   8(%r8), %xmm5
    movsd   -8(%r8), %xmm6

    addsd   %xmm1, %xmm2
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm2
    mulsd   .Lone_eighth(%rip), %xmm2

    movsd   (%r8,%r11), %xmm3
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm4
    mulsd   .Lone_eighth(%rip), %xmm4

    movsd   8(%r8), %xmm5
    movsd   -8(%r8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm6
    mulsd   .Lone_eighth(%rip), %xmm6

    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4
    addsd   (%r8), %xmm4

    movsd   %xmm4, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_one2

.Lend_k2:
    incq    %rbp
    jmp     .Lj_loop2

.Lend_j_loop2:
    incq    %r15
    jmp     .Li_loop2

.Lend_i_loop2:

    decq    %r12
    jmp     .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.Ltwo:
    .double 2.0
.Lone_eighth:
    .double 0.125
.size heat3d, .-heat3d
