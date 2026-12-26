# x86-64 AT&T syntax, Linux System V ABI
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Registers (System V):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Callee-saved: %rbx, %rbp, %r12-%r15
# We also clobber %r8-%r11 and XMM/YMM registers.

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

    # Save tsteps
    movq    %rdi, %rbx        # %rbx = tsteps
    movq    %rsi, %r12        # %r12 = n
    movq    %rdx, %r13        # %r13 = A pointer
    movq    %rcx, %r14        # %r14 = B pointer

    # If n <= 2, no interior points
    cmpq    $3, %r12
    jl      .Ldone

    # Compute n2 = n*n
    movq    %r12, %r15
    imulq   %r12, %r15        # %r15 = n^2

    # Preload 0.125 into a YMM register
    # 0.125 = 1/8 = 0x3FC0000000000000 in IEEE 754 double
    movabs  $0x3FC0000000000000, %rax
    movq    %rax, %xmm0
    movq    %rax, %xmm0       # Load 0.125 into both halves of XMM0
    vshufpd $0x44, %xmm0, %xmm0, %ymm0  # Broadcast to all 4 lanes: [0.125, 0.125, 0.125, 0.125]
    # Actually, let me use a different approach. Let me load properly.
    # 0x3FC0000000000000 in double
    # Let me use vmovapd from a known location or construct it.
    # Better: use the fact that we can do:
    #   vcvtsi2sd won't work easily.
    # Let me just use a memory-based approach with a local variable.
    # Actually, the vshufpd approach: if I load 0.125 into xmm0, then:
    #   vshufpd $0x44, %ymm0, %ymm0, %ymm0 won't work directly.
    # Let me use: vmovapd from stack.

    # Stack is 16-byte aligned after 6 pushes (48 bytes, multiple of 16)
    # Let me reserve space and store the constant.
    # Actually, the 6 pushes already aligned us. Let me just store at (%rsp).
    # But wait, I haven't done sub rsp yet. Let me do it.
    subq    $16, %rsp
    movq    %rax, (%rsp)      # Store 0.125 as double at (%rsp)
    vmovapd (%rsp), %ymm0     # Load 128 bits into lower half of ymm0
    # ymm0 now has [0.125, 0.125, 0, 0]
    # Need to broadcast to all 4 lanes
    vmovapd 16(%rsp), %ymm1   # This would be garbage. Let me just use vshufpd.
    # Use: vshufpd with mask 0x44 to replicate lane 1 to all lanes? No.
    # Let me use: vinsertf128 $1, %ymm0, %ymm0, %ymm0 to copy lower 128 to upper 128
    vinsertf128 $1, %ymm0, %ymm0, %ymm0  # ymm0 = [0.125, 0.125, 0.125, 0.125]

    # Now %ymm0 holds 0.125 in all 4 lanes.

.Ltstep_loop:
    # Pass 1: A -> B (source = %r13, dest = %r14)
    # i from 1 to n-2
    movq    $1, %r8           # %r8 = i
.Lpass1_i_loop:
    # j from 1 to n-2
    movq    $1, %r9           # %r9 = j
.Lpass1_j_loop:
    # base_idx = (i*n + j)*n + 1 = i*n^2 + j*n + 1
    # Byte offset for k=0: (i*n^2 + j*n) * 8
    movq    %r8, %r10
    imulq   %r15, %r10        # i * n^2
    movq    %r9, %r11
    imulq   %r12, %r11        # j * n
    addq    %r10, %r11        # i*n^2 + j*n
    shlq    $3, %r11          # byte offset for k=0

    # Source row base = A + r11
    # Dest row base = B + r11
    # nk = n - 2
    movq    %r12, %rax
    subq    $2, %rax          # %rax = nk = n - 2

    # Number of full AVX chunks (4 doubles each): nk / 4
    movq    %rax, %rbx
    andq    $3, %rbx          # %rbx = remainder (nk % 4)
    movq    %rax, %rcx
    sarq    $2, %rcx          # %rcx = nk / 4 (number of full chunks)

    # Process full chunks
    testq   %rcx, %rcx
    je      .Lpass1j_rem

    # For chunk c (0-indexed), k starts at 1 + 4*c
    # left  offset from row base: 4*c * 8 = 32*c
    # center offset: (4*c + 1) * 8 = 32*c + 8
    # right offset: (4*c + 2) * 8 = 32*c + 16
    movq    $0, %rdi          # chunk index = 0
.Lpass1j_vec_loop:
    # Offset for left = 32 * %rdi
    # Use %rdi as chunk counter
    movq    %rdi, %rsi
    shlq    $5, %rsi          # 32 * chunk

    # Left = source + r11 + rsi
    # Center = source + r11 + rsi + 8
    # Right = source + r11 + rsi + 16
    vmovapd (%r13, %r11, 1, %rsi, 1), %ymm1    # left
    vmovapd 8(%r13, %r11, 1, %rsi, 1), %ymm2   # center
    vmovapd 16(%r13, %r11, 1, %rsi, 1), %ymm3  # right

    # temp = left - 2*center + right
    vaddpd  %ymm2, %ymm2, %ymm4     # 2*center
    vsubpd  %ymm4, %ymm1, %ymm4     # left - 2*center
    vaddpd  %ymm4, %ymm3, %ymm4     # left - 2*center + right
    vmulpd  %ymm0, %ymm4, %ymm4     # * 0.125
    vaddpd  %ymm4, %ymm2, %ymm5     # center + temp

    # Store to dest
    vmovapd %ymm5, 8(%r14, %r11, 1, %rsi, 1)

    incq    %rdi
    cmpq    %rcx, %rdi
    jne     .Lpass1j_vec_loop

.Lpass1j_rem:
    # Handle remainder: %rbx elements (0, 1, 2, or 3)
    testq   %rbx, %rbx
    je      .Lpass1j_next_j

    # Starting k for remainder: 1 + 4*(nk/4) = 1 + (nk - (nk%4))
    movq    %rax, %rdi          # %rdi = nk
    subq    %rbx, %rdi          # %rdi = nk - remainder = 4*(nk/4)
    addq    $1, %rdi            # %rdi = 1 + 4*(nk/4) = starting k
    shlq    $3, %rdi            # %rdi = byte offset for starting k

    movq    %rbx, %rsi          # %rsi = number of remainder elements to process
.Lpass1j_rem_loop:
    # Center at source + r11 + rdi
    # Left at source + r11 + rdi - 8
    # Right at source + r11 + rdi + 8
    movlpd  (%r13, %r11, 1, %rdi, 1), %xmm1     # center
    movlpd  -8(%r13, %r11, 1, %rdi, 1), %xmm2   # left
    movlpd  8(%r13, %r11, 1, %rdi, 1), %xmm3    # right

    # temp = left - 2*center + right
    addsd   %xmm1, %xmm1        # 2*center
    subsd   %xmm1, %xmm2        # left - 2*center
    addsd   %xmm3, %xmm2        # left - 2*center + right
    mulsd   (%rsp), %xmm2       # * 0.125
    addsd   %xmm2, %xmm1        # center + temp

    # Store to dest
    movlpd  %xmm1, 8(%r14, %r11, 1, %rdi, 1)

    addq    $8, %rdi
    decq    %rsi
    jne     .Lpass1j_rem_loop

.Lpass1j_next_j:
    # Next j
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lpass1_j_loop      # while j < n-1, i.e., j <= n-2

    # Next i
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lpass1_i_loop      # while i < n-1, i.e., i <= n-2

    # Pass 2: B -> A (source = %r14, dest = %r13)
    movq    $1, %r8           # %r8 = i
.Lpass2_i_loop:
    movq    $1, %r9           # %r9 = j
.Lpass2_j_loop:
    movq    %r8, %r10
    imulq   %r15, %r10        # i * n^2
    movq    %r9, %r11
    imulq   %r12, %r11        # j * n
    addq    %r10, %r11        # i*n^2 + j*n
    shlq    $3, %r11          # byte offset for k=0

    movq    %r12, %rax
    subq    $2, %rax          # %rax = nk = n - 2

    movq    %rax, %rbx
    andq    $3, %rbx          # %rbx = remainder
    movq    %rax, %rcx
    sarq    $2, %rcx          # %rcx = nk / 4

    testq   %rcx, %rcx
    je      .Lpass2j_rem

    movq    $0, %rdi
.Lpass2j_vec_loop:
    movq    %rdi, %rsi
    shlq    $5, %rsi          # 32 * chunk

    vmovapd (%r14, %r11, 1, %rsi, 1), %ymm1    # left
    vmovapd 8(%r14, %r11, 1, %rsi, 1), %ymm2   # center
    vmovapd 16(%r14, %r11, 1, %rsi, 1), %ymm3  # right

    vaddpd  %ymm2, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm5

    vmovapd %ymm5, 8(%r13, %r11, 1, %rsi, 1)

    incq    %rdi
    cmpq    %rcx, %rdi
    jne     .Lpass2j_vec_loop

.Lpass2j_rem:
    testq   %rbx, %rbx
    je      .Lpass2j_next_j

    movq    %rax, %rdi
    subq    %rbx, %rdi
    addq    $1, %rdi
    shlq    $3, %rdi

    movq    %rbx, %rsi
.Lpass2j_rem_loop:
    movlpd  (%r14, %r11, 1, %rdi, 1), %xmm1
    movlpd  -8(%r14, %r11, 1, %rdi, 1), %xmm2
    movlpd  8(%r14, %r11, 1, %rdi, 1), %xmm3

    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   (%rsp), %xmm2
    addsd   %xmm2, %xmm1

    movlpd  %xmm1, 8(%r13, %r11, 1, %rdi, 1)

    addq    $8, %rdi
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
