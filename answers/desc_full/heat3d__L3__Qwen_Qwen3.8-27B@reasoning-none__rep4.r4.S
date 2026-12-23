    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx        # %rbx = tsteps
    movq    %rsi, %r12        # %r12 = n
    movq    %rdx, %r13        # %r13 = A pointer
    movq    %rcx, %r14        # %r14 = B pointer

    # If n <= 2, no interior points
    cmpq    $3, %r12
    jl      .Ldone

    # Reserve 16 bytes on stack for the constant 0.125
    subq    $16, %rsp

    # Compute n2 = n*n
    movq    %r12, %r15
    imulq   %r12, %r15        # %r15 = n^2

    # Preload 0.125 into YMM register
    # 0.125 = 1/8 = 0x3FC0000000000000
    movabs  $0x3FC0000000000000, %rax
    movq    %rax, (%rsp)
    vmovapd (%rsp), %ymm0     # ymm0 = [0.125, 0.125, 0, 0]
    # Broadcast to upper 128 bits
    vmovshdup %xmm0, %xmm0    # xmm0 = [0.125, 0.125]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # ymm0 = [0.125, 0.125, 0.125, 0.125]

.Ltstep_loop:
    # Pass 1: A -> B (source = %r13, dest = %r14)
    movq    $1, %r8           # %r8 = i
.Lpass1_i_loop:
    movq    $1, %r9           # %r9 = j
.Lpass1_j_loop:
    # Compute row base offset: (i*n + j)*n in bytes
    movq    %r8, %r10
    imulq   %r15, %r10        # i * n^2
    movq    %r9, %r11
    imulq   %r12, %r11        # j * n
    addq    %r10, %r11        # i*n^2 + j*n
    shlq    $3, %r11          # byte offset for k=0

    # nk = n - 2 (number of interior points along k)
    movq    %r12, %rax
    subq    $2, %rax          # %rax = nk

    # Number of full AVX chunks and remainder
    movq    %rax, %rdi
    andq    $3, %rdi          # %rdi = remainder
    movq    %rax, %rcx
    sarq    $2, %rcx          # %rcx = nk / 4

    # Process full chunks
    testq   %rcx, %rcx
    je      .Lpass1j_rem

    movq    $0, %rdx          # chunk counter
.Lpass1j_vec_loop:
    # Compute byte offset for this chunk
    movq    %rdx, %rsi
    shlq    $5, %rsi          # 32 * d

    # Add to base offset
    movq    %r11, %rdi
    addq    %rsi, %rdi        # total offset

    # Left:  base + offset
    # Center: base + offset + 8
    # Right:  base + offset + 16
    vmovapd (%r13, %rdi), %ymm1        # left
    vmovapd 8(%r13, %rdi), %ymm2       # center
    vmovapd 16(%r13, %rdi), %ymm3      # right

    # temp = left - 2*center + right
    vaddpd  %ymm2, %ymm2, %ymm4        # 2*center
    vsubpd  %ymm4, %ymm1, %ymm4        # left - 2*center
    vaddpd  %ymm4, %ymm3, %ymm4        # left - 2*center + right
    vmulpd  %ymm0, %ymm4, %ymm4        # * 0.125
    vaddpd  %ymm4, %ymm2, %ymm5        # center + temp

    # Store to dest
    vmovapd %ymm5, 8(%r14, %rdi)

    incq    %rdx
    cmpq    %rcx, %rdx
    jne     .Lpass1j_vec_loop

.Lpass1j_rem:
    # Handle remainder
    testq   %rdi, %rdi
    je      .Lpass1j_next_j

    # Starting k for remainder: 1 + 4*(nk/4)
    movq    %rax, %rdx              # %rdx = nk
    subq    %rdi, %rdx              # %rdx = nk - remainder = 4*(nk/4)
    addq    $1, %rdx                # %rdx = 1 + 4*(nk/4) = starting k index
    shlq    $3, %rdx                # byte offset for starting k

    movq    %rdi, %rsi              # %rsi = number of remainder elements
.Lpass1j_rem_loop:
    # Compute total offset
    movq    %r11, %r10
    addq    %rdx, %r10              # total offset

    # Center at source + r10
    # Left at source + r10 - 8
    # Right at source + r10 + 8
    movlpd  (%r13, %r10), %xmm1     # center
    movlpd  -8(%r13, %r10), %xmm2   # left
    movlpd  8(%r13, %r10), %xmm3    # right

    # temp = left - 2*center + right
    addsd   %xmm1, %xmm1            # 2*center
    subsd   %xmm1, %xmm2            # left - 2*center
    addsd   %xmm3, %xmm2            # left - 2*center + right
    mulsd   (%rsp), %xmm2           # * 0.125
    addsd   %xmm2, %xmm1            # center + temp

    # Store to dest
    movlpd  %xmm1, 8(%r14, %r10)

    addq    $8, %rdx
    decq    %rsi
    jne     .Lpass1j_rem_loop

.Lpass1j_next_j:
    # Next j
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lpass1_j_loop          # while j < n-1

    # Next i
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lpass1_i_loop          # while i < n-1

    # Pass 2: B -> A (source = %r14, dest = %r13)
    movq    $1, %r8
.Lpass2_i_loop:
    movq    $1, %r9
.Lpass2_j_loop:
    # Compute row base offset: (i*n + j)*n in bytes
    movq    %r8, %r10
    imulq   %r15, %r10            # i * n^2
    movq    %r9, %r11
    imulq   %r12, %r11            # j * n
    addq    %r10, %r11            # i*n^2 + j*n
    shlq    $3, %r11              # byte offset for k=0

    # nk = n - 2
    movq    %r12, %rax
    subq    $2, %rax              # %rax = nk

    # Number of full AVX chunks and remainder
    movq    %rax, %rdi
    andq    $3, %rdi              # %rdi = remainder
    movq    %rax, %rcx
    sarq    $2, %rcx              # %rcx = nk / 4

    testq   %rcx, %rcx
    je      .Lpass2j_rem

    movq    $0, %rdx
.Lpass2j_vec_loop:
    # Compute byte offset for this chunk
    movq    %rdx, %rsi
    shlq    $5, %rsi              # 32 * d

    # Add to base offset
    movq    %r11, %rdi
    addq    %rsi, %rdi            # total offset

    # Left:  base + offset
    # Center: base + offset + 8
    # Right:  base + offset + 16
    vmovapd (%r14, %rdi), %ymm1        # left
    vmovapd 8(%r14, %rdi), %ymm2       # center
    vmovapd 16(%r14, %rdi), %ymm3      # right

    vaddpd  %ymm2, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm5

    vmovapd %ymm5, 8(%r13, %rdi)

    incq    %rdx
    cmpq    %rcx, %rdx
    jne     .Lpass2j_vec_loop

.Lpass2j_rem:
    testq   %rdi, %rdi
    je      .Lpass2j_next_j

    movq    %rax, %rdx
    subq    %rdi, %rdx
    addq    $1, %rdx
    shlq    $8, %rdx              # byte offset for starting k (should be shlq $3)

    movq    %rdi, %rsi
.Lpass2j_rem_loop:
    # Compute total offset
    movq    %r11, %r10
    addq    %rdx, %r10            # total offset

    movlpd  (%r14, %r10), %xmm1
    movlpd  -8(%r14, %r10), %xmm2
    movlpd  8(%r14, %r10), %xmm3

    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   (%rsp), %xmm2
    addsd   %xmm2, %xmm1

    movlpd  %xmm1, 8(%r13, %r10)

    addq    $8, %rdx
    decq    %rsi
    jne     .Lpass2j_rem_loop

.Lpass2j_next_j:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lpass2_j_loop

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lpass2_i_loop

    # End of one tstep
    decq    %rbx
    jne     .Ltstep_loop

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
