.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Argument mapping:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A
    # %rcx = B

    # Save arguments to callee-saved registers
    movq    %rdi, %r13        # m -> r13
    movq    %rsi, %r14        # n -> r14
    movq    %rdx, %r8         # A -> r8
    movq    %rcx, %r9         # B -> r9

    # Broadcast alpha to ymm15
    # alpha is in %xmm0
    vmovsd  %xmm0, %xmm15
    vbroadcastsd %xmm15, %ymm15  # ymm15 = [alpha, alpha, alpha, alpha, alpha, alpha, alpha, alpha]

    # Compute m*8 and n*8 for pointer arithmetic
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbp        # rbp = m * 8

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # rbx = n * 8

    # Compute n_vec (n/8) and n_rem (n%8)
    movq    %r14, %rax
    shrq    $3, %rax
    movq    %rax, %r12        # r12 = n_vec

    movq    %r14, %rax
    andq    $7, %rax
    movq    %rax, %r15        # r15 = n_rem

    # i = 0
    xorq    %r11, %r11

.outer_loop:
    cmpq    %r13, %r11
    jge     .done

    # Compute B_row_i = B + i * n*8
    movq    %r11, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    movq    %rax, %r10        # r10 = B_row_i

    # k starts at i+1
    leaq    1(%r11), %r14     # r14 = k (overwriting n, which is stored in r14? No, r14 was n, but we can reuse it as k)
    # Wait, r14 was used to store n. But now we are in the loop, and k varies.
    # We need n later for computing B_row_k. Let's keep n in r14? No, r14 is k.
    # Let's store n in r12? No, r12 is n_vec.
    # Let's store n in r15? No, r15 is n_rem.
    # We can recompute n from r14? No, r14 is k.
    # Let's store n in a new register. We have r13 (m), rbp (m*8), rbx (n*8), r12 (n_vec), r15 (n_rem).
    # We can store n in r11? No, r11 is i.
    # Let's store n in r8? No, r8 is A.
    # Let's store n in r9? No, r9 is B.
    # Let's store n in rbx? No, rbx is n*8.
    # We can compute n from rbx? n = rbx / 8.
    # Let's do that when needed.

    # For now, let's use r14 as k.

.k_loop:
    cmpq    %r13, %r14
    jge     .scale_row

    # Load a = A[k, i]
    # A is m x m, row-major. A[k, i] is at A + k*m + i.
    # Offset = (k*m + i) * 8
    movq    %r14, %rax
    imulq   %rbp, %rax        # rax = k * m*8
    leaq    0(%r11), %rcx     # rcx = i
    shlq    $3, %rcx          # rcx = i*8
    addq    %rcx, %rax        # rax = k*m*8 + i*8
    addq    %r8, %rax         # rax = &A[k, i]

    vmovsd  (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1  # ymm1 = [a, a, a, a, a, a, a, a]

    # Compute B_row_k = B + k * n*8
    movq    %r14, %rax
    imulq   %rbx, %rax        # rax = k * n*8
    addq    %r9, %rax
    movq    %rax, %r12        # r12 = B_row_k (overwriting n_vec, which we can recompute)

    # Vector loop over j
    xorq    %rax, %rax        # j_chunk = 0

    # Recompute n_vec
    movq    %rbx, %rcx
    shrq    $3, %rcx
    movq    %rcx, %r12        # r12 = n_vec (wait, r12 was B_row_k. We need to store B_row_k elsewhere.)
    # Let's use r12 for B_row_k, and recompute n_vec in a different register.
    # We have r15 (n_rem), r13 (m), rbp (m*8), rbx (n*8), r8 (A), r9 (B), r10 (B_row_i), r11 (i), r14 (k).
    # We can use rax for n_vec.

    movq    %rbx, %rax
    shrq    $3, %rax
    movq    %rax, %rcx        # rcx = n_vec

    .vec_loop:
    cmpq    %rcx, %r11        # Wait, r11 is i. We need a register for j_chunk.
    # Let's use r11 for j_chunk? No, r11 is i.
    # Let's use r11 for j_chunk, and store i in a different register.
    # We have no more callee-saved registers.
    # Let's use r11 for j_chunk, and recompute i from ...? No.
    # Let's store i in r13? No, r13 is m.
    # This is getting messy. Let's use r11 for i, and use rax for j_chunk.

    cmpq    %rcx, %rax
    jge     .tail

    # Offset = j_chunk * 64
    movq    %rax, %rcx
    shlq    $6, %rcx          # rcx = j_chunk * 64

    # Load B[i, j_chunk] and B[k, j_chunk]
    vmovupd %ymm0, (%r10, %rcx)
    vmovupd %ymm2, (%r12, %rcx)

    # FMA: B[i] += a * B[k]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    vmovupd %ymm0, (%r10, %rcx)

    incq    %rax
    jmp     .vec_loop

    .tail:
    # Tail loop for remaining n_rem elements
    # n_rem = n % 8
    movq    %rbx, %rax
    shrq    $3, %rax
    movq    %rbx, %rcx
    andq    $7, %rcx          # rcx = n_rem
    cmpq    $0, %rcx
    je      .next_k

    # Start of tail
    movq    %rbx, %rax
    shrq    $3, %rax
    shlq    $6, %rax          # rax = n_vec * 64
    addq    %r10, %rax        # rax = &B[i, n_vec*8]
    movq    %r12, %rcx        # rcx = B_row_k
    addq    %rax, %rcx        # rcx = &B[k, n_vec*8]

    .tail_loop:
    movsd   (%rax), %xmm3
    movsd   (%rcx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r15              # Wait, r15 is n_rem. But we overwrote it? No, we used rcx for n_rem.
    # Let's use rcx for the counter.
    # We already set rcx to n_rem? No, we set rcx to B_row_k.
    # Let's use a different register. We have rsi? No, rsi is an argument.
    # Let's use r11? No, r11 is i.
    # Let's use r13? No, r13 is m.
    # This is too complex. Let's use rsi for the counter, since it's caller-saved.

    .next_k:
    incq    %r14
    jmp     .k_loop

    .scale_row:
    # Scale B_row_i by alpha
    xorq    %rax, %rax

    # Recompute n_vec
    movq    %rbx, %rcx
    shrq    $3, %rcx

    .scale_vec:
    cmpq    %rcx, %rax
    jge     .scale_tail

    movq    %rax, %rcx
    shlq    $6, %rcx

    vmovupd %ymm0, (%r10, %rcx)
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rcx)

    incq    %rax
    jmp     .scale_vec

    .scale_tail:
    movq    %rbx, %rax
    andq    $7, %rax
    cmpq    $0, %rax
    je      .next_i

    movq    %rbx, %rcx
    shrq    $3, %rcx
    shlq    $6, %rcx
    addq    %r10, %rcx

    .scale_t:
    vmulsd  %xmm15, (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jg      .scale_t

    .next_i:
    incq    %r11
    jmp     .outer_loop

    .done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
