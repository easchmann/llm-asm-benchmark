    .text
    .globl heat3d
    .type heat3d, @function

.section .rodata
.align 32
.L_0125:
    .double 0.125, 0.125, 0.125, 0.125
.L_025:
    .double 0.25, 0.25, 0.25, 0.25
.L_0125s:
    .double 0.125
.L_025s:
    .double 0.25

.text

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Store n in %rbx (preserved)
    movq    %rsi, %rbx

    # Store tsteps in %r12 (preserved)
    movq    %rdi, %r12

    # Compute strides:
    # %r8 = n * 8   (bytes per j step)
    # %r9 = n * n * 8 (bytes per i step)
    movq    %rbx, %rax
    shlq    $3, %rax                # %rax = n * 8
    movq    %rax, %r8
    imulq   %rbx, %rax              # %rax = n * n * 8
    movq    %rax, %r9

    # Compute loop upper bound: n - 1 in %r10
    leaq    -1(%rbx), %r10

    # If n < 3, just return (not needed for spec, but safe)
    cmpq    $3, %rbx
    jl      .Ldone

    # Outer tsteps loop
.Ltloop:
    testq   %r12, %r12
    jz      .Ldone

    # ------------------------------------------------------------------
    # Phase 1: B = f(A)
    # i loop: i = 1 .. n-2
    movq    $1, %r13                # i = 1
.Li1:
    cmpq    %r10, %r13
    jge     .Lend_i1

    # Base for i in A and B
    # A_i_base = A + i*r9
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %rdx, %rax              # A_i_base
    movq    %rax, %r14

    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %rcx, %rax              # B_i_base
    movq    %rax, %r15

    # j loop: j = 1 .. n-2
    movq    $1, %rbp                # j = 1
.Lj1:
    cmpq    %r10, %rbp
    jge     .Lend_j1

    # Compute j offset = j * r8
    movq    %rbp, %rax
    imulq   %r8, %rax              # j*r8

    # A_center = A_i_base + j*r8 + 8  (skip k=0)
    leaq    8(%r14,%rax), %rsi     # pointer to A center (k=1)
    # B_center = B_i_base + j*r8 + 8
    leaq    8(%r15,%rax), %rdi     # pointer to B center (k=1)

    # K = n-2
    movq    %rbx, %rcx
    subq    $2, %rcx               # K = n-2

    # vec_count = K/4, rem = K%4
    movq    %rcx, %r11             # K
    shrq    $2, %r11               # vec_count
    movq    %rcx, %rax
    andq    $3, %rax               # rem - store in %rax (free register)

    # Load vector constants
    vmovapd .L_0125(%rip), %ymm2   # 0.125 in all lanes
    vmovapd .L_025(%rip), %ymm3    # 0.25 in all lanes

    # Vector loop - process 4 elements at a time
    testq   %r11, %r11
    jz      .Lscalar_loop1

.Lvec_loop1:
    # Load 4 doubles from A_center
    vmovupd (%rsi), %ymm0          # center

    # Sum of six neighbors
    # A[i+1][j][k]
    vmovupd (%rsi,%r9), %ymm1
    # A[i-1][j][k] - use separate compute
    movq    %rsi, %rbx             # temp
    subq    %r9, %rbx
    vmovupd (%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    # A[i][j+1][k]
    vaddpd  (%rsi,%r8), %ymm1, %ymm1
    # A[i][j-1][k]
    movq    %rsi, %rbx
    subq    %r8, %rbx
    vmovupd (%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    # A[i][j][k+1]
    vaddpd  8(%rsi), %ymm1, %ymm1
    # A[i][j][k-1]
    vaddpd  -8(%rsi), %ymm1, %ymm1

    # ymm1 = sum of six neighbors
    # result = 0.125*sum + 0.25*center
    vmulpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm0

    # Store to B_center
    vmovupd %ymm0, (%rdi)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdi

    decq    %r11
    jnz     .Lvec_loop1

    # Scalar remainder loop - handle remaining elements
.Lscalar_loop1:
    testq   %rax, %rax
    jz      .Lend_k1

.Lscalar_elem1:
    # Load scalar center
    movsd   (%rsi), %xmm0

    # Sum of six neighbors
    movsd   (%rsi,%r9), %xmm1      # A[i+1]
    movq    %rsi, %rbx
    subq    %r9, %rbx
    movsd   (%rbx), %xmm4
    addsd   %xmm4, %xmm1           # A[i-1]
    movsd   (%rsi,%r8), %xmm4      # A[j+1]
    addsd   %xmm4, %xmm1
    movq    %rsi, %rbx
    subq    %r8, %rbx
    movsd   (%rbx), %xmm4
    addsd   %xmm4, %xmm1           # A[j-1]
    movsd   8(%rsi), %xmm4         # A[k+1]
    addsd   %xmm4, %xmm1
    movsd   -8(%rsi), %xmm4        # A[k-1]
    addsd   %xmm4, %xmm1

    # result = 0.125*sum + 0.25*center
    movsd   .L_0125s(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    movsd   .L_025s(%rip), %xmm8
    mulsd   %xmm8, %xmm0
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rdi)

    # Advance pointers by 8 bytes
    addq    $8, %rsi
    addq    $8, %rdi

    decq    %rax
    jnz     .Lscalar_elem1

.Lend_k1:
    # increment j
    incq    %rbp
    jmp     .Lj1

.Lend_j1:
    # increment i
    incq    %r13
    jmp     .Li1

.Lend_i1:
    # ------------------------------------------------------------------
    # Phase 2: A = f(B)  (swap roles of A and B)
    # i loop
    movq    $1, %r13                # i = 1
.Li2:
    cmpq    %r10, %r13
    jge     .Lend_i2

    # Base for i in B (source) and A (dest)
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %rcx, %rax              # B_i_base
    movq    %rax, %r14

    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %rdx, %rax              # A_i_base
    movq    %rax, %r15

    # j loop
    movq    $1, %rbp                # j = 1
.Lj2:
    cmpq    %r10, %rbp
    jge     .Lend_j2

    # Compute j offset
    movq    %rbp, %rax
    imulq   %r8, %rax              # j*r8

    # read from B, write to A
    leaq    8(%r14,%rax), %rsi     # pointer to B center (source)
    leaq    8(%r15,%rax), %rdi     # pointer to A center (dest)

    # K = n-2
    movq    %rbx, %rcx
    subq    $2, %rcx
    movq    %rcx, %r11             # K
    shrq    $2, %r11               # vec_count
    movq    %rcx, %rax
    andq    $3, %rax               # rem

    # Load constants again
    vmovapd .L_0125(%rip), %ymm2
    vmovapd .L_025(%rip), %ymm3

    # Vector loop
    testq   %r11, %r11
    jz      .Lscalar_loop2

.Lvec_loop2:
    vmovupd (%rsi), %ymm0          # center (from B)
    vmovupd (%rsi,%r9), %ymm1      # B[i+1]
    movq    %rsi, %rbx
    subq    %r9, %rbx
    vmovupd (%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1    # B[i-1]
    vaddpd  (%rsi,%r8), %ymm1, %ymm1  # B[j+1]
    movq    %rsi, %rbx
    subq    %r8, %rbx
    vmovupd (%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1    # B[j-1]
    vaddpd  8(%rsi), %ymm1, %ymm1  # B[k+1]
    vaddpd  -8(%rsi), %ymm1, %ymm1 # B[k-1]

    vmulpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm0

    vmovupd %ymm0, (%rdi)         # store to A

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r11
    jnz     .Lvec_loop2

.Lscalar_loop2:
    testq   %rax, %rax
    jz      .Lend_k2

.Lscalar_elem2:
    movsd   (%rsi), %xmm0
    movsd   (%rsi,%r9), %xmm1
    movq    %rsi, %rbx
    subq    %r9, %rbx
    movsd   (%rbx), %xmm4
    addsd   %xmm4, %xmm1
    movsd   (%rsi,%r8), %xmm4
    addsd   %xmm4, %xmm1
    movq    %rsi, %rbx
    subq    %r8, %rbx
    movsd   (%rbx), %xmm4
    addsd   %xmm4, %xmm1
    movsd   8(%rsi), %xmm4
    addsd   %xmm4, %xmm1
    movsd   -8(%rsi), %xmm4
    addsd   %xmm4, %xmm1

    movsd   .L_0125s(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    movsd   .L_025s(%rip), %xmm8
    mulsd   %xmm8, %xmm0
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lscalar_elem2

.Lend_k2:
    incq    %rbp
    jmp     .Lj2

.Lend_j2:
    incq    %r13
    jmp     .Li2

.Lend_i2:

    # Decrement tsteps
    decq    %r12
    jmp     .Ltloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
