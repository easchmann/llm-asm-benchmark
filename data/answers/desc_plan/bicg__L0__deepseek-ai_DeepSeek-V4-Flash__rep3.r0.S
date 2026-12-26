    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r13          # m in r13
    movq    %rsi, %r14          # n in r14
    movq    %rdx, %r12          # A base
    movq    %rcx, %r15          # s base
    movq    %r8,  %rbx          # q base (will re-purpose rbx later)
    movq    %r9,  %r10          # p base

    # Load r from stack at 16(%rbp) (after push of rbp, first arg is at 16)
    movq    16(%rbp), %r11      # r base

    # Compute row stride: m*8
    imulq   $8, %r13, %rbp      # rbp = m*8 (but we overwrite frame pointer, we'll use it as stride)

    # Init s to zero
    xorps   %xmm0, %xmm0
    movq    %r15, %rax          # s pointer
    movq    %r13, %rcx          # m
    # Vector init for m>=4
    movq    %rcx, %rdx
    andq    $-4, %rdx           # rdx = m & ~3
    je      .L_init_scalar
.L_init_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rdx
    jnz     .L_init_vec
.L_init_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx
    je      .L_init_done
.L_init_tail:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rdx
    jnz     .L_init_tail
.L_init_done:

    # Main outer loop over i = 0 .. n-1
    xorq    %r8, %r8            # i = 0
.L_outer:
    cmpq    %r14, %r8
    jge     .L_done

    # q[i] = 0.0
    movq    %rbx, %rax
    movq    %r8, %rdx
    imulq   $8, %rdx, %rdx
    addq    %rdx, %rax
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    # Load r[i] and broadcast
    leaq    (%r11,%rdx), %rax   # &r[i]
    vbroadcastsd (%rax), %ymm4  # ymm4 = r[i] in all lanes

    # Prepare pointers for inner loop
    movq    %r12, %rax          # A row base
    imulq   %rbp, %r8, %rcx     # offset = i * (m*8)
    addq    %rcx, %rax          # A_row = A + offset
    movq    %r10, %rcx          # p pointer
    movq    %r15, %rdx          # s pointer

    # Vectorized inner loop for j=0..(m&~3)-1 step 4
    movq    %r13, %r9
    andq    $-4, %r9            # m & ~3
    je      .L_tail
    vpxor   %ymm3, %ymm3, %ymm3 # q accumulator = 0
    movq    %r9, %rsi           # loop counter (blocks of 4)
.L_vec_inner:
    vmovupd (%rax), %ymm0       # A[j..j+3]
    vmovupd (%rcx), %ymm1       # p[j..j+3]

    # s[j..j+3] += r[i] * A[j..j+3]
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm4, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx)

    # q accumulator += A * p
    vfmadd231pd %ymm0, %ymm1, %ymm3

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %rsi
    jnz     .L_vec_inner

    # Horizontal add ymm3 -> scalar
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm7
    # Add to q[i]
    movq    %rbx, %rax
    movq    %r8, %rdx
    imulq   $8, %rdx, %rdx
    addq    %rdx, %rax          # &q[i]
    movsd   (%rax), %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, (%rax)

L_tail:
    # Scalar tail for remaining j
    movq    %r13, %r9
    andq    $3, %r9             # remainder
    je      .L_next_i
    # Recompute tail start: j = m & ~3
    movq    %r13, %rsi
    andq    $-4, %rsi
    # Recompute A_row for tail
    movq    %r12, %rax
    imulq   %rbp, %r8, %rcx
    addq    %rcx, %rax
    addq    %rsi, %rax          # A + i*m + tail_start
    leaq    (%r10,%rsi,8), %rcx # p + tail_start
    leaq    (%r15,%rsi,8), %rdx # s + tail_start
    # Compute q[i] address
    movq    %rbx, %rdi
    imulq   $8, %r8, %r??       # We'll use r9 as counter
    addq    %r??
    # Actually just accumulate in scalar
    movsd   (%rdi), %xmm5       # q[i] (possibly from vector)
    .L_tail_loop:
        movsd   (%rax), %xmm0   # A
        movsd   (%rcx), %xmm1   # p
        # s += r_i * A
        movsd   (%rdx), %xmm2   # s[j]
        movapd  %xmm4, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   %xmm6, %xmm2
        movsd   %xmm2, (%rdx)
        # q += A*p
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, %xmm5
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        subq    $1, %r9
        jnz     .L_tail_loop
    # Store q[i]
    movq    %rbx, %rax
    movq    %r8, %rdx
    imulq   $8, %rdx, %rdx
    addq    %rdx, %rax
    movsd   %xmm5, (%rax)

.L_next_i:
    incq    %r8
    jmp     .L_outer

.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
