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
    # A_base = A + ((i*n + j)*n + 1)*8
    # For simplicity, compute byte offsets:
    # offset = i*n*n + j*n + 1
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
    # If n-2 <= 0, skip (shouldn't happen as n>=3, but safe)
    cmpq    $0, %rax
    jle     .Lend_j_loop1       # safety

    # Vectorized loop: process 4 doubles at a time
    # We'll loop while k_count >= 4
    movq    %rax, %rdi          # rdi = k_count
    shrq    $2, %rdi            # number of full vector iterations
    jz      .Lscalar_loop1      # if zero, go scalar

    # Precompute constants vector: 0.125 and 2.0
    movq    $0x3FC0000000000000, %rax   # 0.125 as double
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = 0.125

    movq    $0x4000000000000000, %rax   # 2.0
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = 2.0

    # Vector loop counter
    xorl    %ecx, %ecx          # k vector counter

.Lvec_loop1:
    cmpq    %rdi, %rcx
    jge     .Lvec_done1

    # Load 4 doubles from A at positions:
    # center (r8 + 0)
    # i+1 (r8 + stride_i)
    # i-1 (r8 - stride_i)
    # j+1 (r8 + stride_j)
    # j-1 (r8 - stride_j)
    # k+1 (r8 + 8)
    # k-1 (r8 - 8)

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

    # Similarly for j
    vaddpd  %ymm5, %ymm6, %ymm10   # j+1 + j-1
    vmulpd  %ymm1, %ymm2, %ymm11   # 2*center
    vsubpd  %ymm11, %ymm10, %ymm10 # j+1+j-1-2*center
    vmulpd  %ymm0, %ymm10, %ymm10  # *0.125

    # Similarly for k
    vaddpd  %ymm7, %ymm8, %ymm11   # k+1 + k-1
    vmulpd  %ymm1, %ymm2, %ymm12   # 2*center
    vsubpd  %ymm12, %ymm11, %ymm11 # k+1+k-1-2*center
    vmulpd  %ymm0, %ymm11, %ymm11  # *0.125

    # Sum terms and add center
    vaddpd  %ymm9, %ymm10, %ymm13
    vaddpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm2, %ymm13, %ymm13  # + center

    # Store to B
    vmovupd %ymm13, (%r9)

    # Advance pointers and loop count
    addq    $32, %r8            # +4 doubles
    addq    $32, %r9
    incq    %rcx
    jmp     .Lvec_loop1

.Lvec_done1:
    # Handle remainder (0 to 3 elements)
    shlq    $2, %rdi           # rdi = number of vector-processed k's
    movq    %rax, %rcx          # rcx = total k_count
    subq    %rdi, %rcx          # rc = remaining k's

    # r8 now points to k index = 1 + 4*vec_iter
    # We'll process remaining scalar

.Lscalar_loop1:
    testq   %rcx, %rcx
    jz      .Lend_k1

.Lscalar_one1:
    # Load center
    movsd   (%r8), %xmm0        # center
    # i+1
    movsd   (%r8,%r10), %xmm1
    # i-1
    movq    %r10, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm2
    # j+1
    movsd   (%r8,%r11), %xmm3
    # j-1
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4
    # k+1
    movsd   8(%r8), %xmm5
    # k-1
    movsd   -8(%r8), %xmm6

    # Compute i term
    addsd   %xmm1, %xmm2        # i+1 + i-1
    movsd   (%r8), %xmm0
    mulsd   .Ltwo(%rip), %xmm0  # 2*center
    subsd   %xmm0, %xmm2        # i+1+i-1 - 2*center
    mulsd   .Lone_eighth(%rip), %xmm2

    # j term
    movsd   (%r8,%r11), %xmm3
    movq    %r11, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   (%r8), %xmm0        # reload center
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
    addsd   (%r8), %xmm4        # + center

    # Store to B
    movsd   %xmm4, (%r9)

    # Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_one1

.Lend_k1:
    # Continue j loop
    incq    %rbp                # j++
    jmp     .Lj_loop1

.Lend_j_loop1:
    incq    %r15                # i++
    jmp     .Li_loop1

.Lend_i_loop1:

    # ---------- Second set: compute A from B ----------
    # Same logic but swap source/dest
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

    # Compute base pointers (destination A, source B)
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
    jz      .Lscalar_loop2

    # Constants (reload)
    movq    $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq    $0x4000000000000000, %rax
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1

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
    shlq    $2, %rdi
    movq    %rax, %rcx
    subq    %rdi, %rcx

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

    # Decrement timestep counter
    decq    %r12
    jmp     .Ltstep

.Ldone:
    # Restore callee-saved registers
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
