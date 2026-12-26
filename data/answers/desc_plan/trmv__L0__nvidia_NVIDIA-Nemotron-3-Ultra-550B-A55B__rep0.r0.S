.section .text
.globl trmv
.type trmv, @function
trmv:
    pushq   %rbx                    # save callee-saved RBX
    movq    %rdi, %rbx              # RBX = n
    movq    %rsi, %r8               # R8 = row_ptr (initially L)
    # RDX = x_base (unchanged)
    # RCX = y_base (unchanged)
    leaq    (,%rbx,8), %r10         # R10 = n*8 (row stride in bytes)
    xorq    %r9, %r9                # R9 = i = 0

    .p2align 4
.Louter_loop:
    # Clear vector and scalar accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5

    # Compute number of full vectors (vec_cnt) and remainder elements (rem)
    movq    %r9, %rax
    incq    %rax                    # RAX = i+1
    movq    %rax, %r11
    shrq    $2, %rax                # RAX = vec_cnt = (i+1) >> 2
    andq    $3, %r11                # R11 = rem = (i+1) & 3

    # Set up pointers for inner loops
    movq    %r8, %rsi               # RSI = L_ptr = row_ptr
    movq    %rdx, %rdi              # RDI = x_ptr = x_base

    # Vectorized inner loop (4 doubles per iteration)
    testq   %rax, %rax
    jz      .Lrem_loop
.Lvec_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles from L
    vmovupd (%rdi), %ymm2           # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi               # advance L_ptr by 32 bytes
    addq    $32, %rdi               # advance x_ptr by 32 bytes
    decq    %rax
    jnz     .Lvec_loop

    # Scalar remainder loop (1-3 elements)
.Lrem_loop:
    testq   %r11, %r11
    jz      .Lhoriz
.Lscalar_loop:
    movsd   (%rsi), %xmm3
    movsd   (%rdi), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm5
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lscalar_loop

    # Horizontal reduction of YMM0 + scalar remainder
.Lhoriz:
    vextractf128 $1, %ymm0, %xmm1   # extract high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> both lanes = sum of 4
    addsd   %xmm5, %xmm0            # add scalar remainder

    # Store result y[i]
    movsd   %xmm0, (%rcx, %r9, 8)

    # Advance outer loop
    incq    %r9                     # i++
    addq    %r10, %r8               # row_ptr += n*8
    cmpq    %rbx, %r9
    jne     .Louter_loop

    vzeroupper                      # avoid AVX-SSE transition penalty
    popq    %rbx
    ret
.size trmv, .-trmv
