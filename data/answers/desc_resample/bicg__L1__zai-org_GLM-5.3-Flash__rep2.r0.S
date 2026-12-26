# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# A is n x m, row-major: A[i*m + j] = A[i][j]
# s[j] = sum_i r[i] * A[i][j]        (m elements)
# q[i] = sum_j A[i][j] * p[j]        (n elements)
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX/AVX2 (no AVX-512, no FMA).
#
# Register usage:
#   rdi = m            rsi = n (row counter)   rdx = A (base)
#   rcx = s (base)     r8  = q (cursor)        r9  = p (base)
#   r10 = r (cursor)   [rsp+24] = r argument (after 2 pushes)
#   rbx = current row cursor into A     (callee-saved)
#   r12 = current cursor into s         (callee-saved)
#   r11 = current cursor into p (temp)
#   rax = remaining element count in inner loop
#   ymm0 = q accumulator, ymm3 = broadcasted r[i], ymm1/ymm2/ymm4 = temps

    .text
    .globl bicg
    .p2align 4
bicg:
    pushq   %rbx
    pushq   %r12

    movq    24(%rsp), %r10          # r pointer (7th argument)

    # ---------------------------------------------------------------
    # Zero s[0..m-1]
    # ---------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0 (128-bit AVX op clears upper lane)
    movq    %rdi, %rax              # count = m
    movq    %rcx, %r11              # ptr = s
.Lzero_vec:
    cmpq    $4, %rax
    jb      .Lzero_tail
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    testq   $2, %rax
    jz      .Lzero_one
    vmovupd %xmm0, (%r11)
    addq    $16, %r11
.Lzero_one:
    testq   $1, %rax
    jz      .Lmain_init
    vmovsd  %xmm0, (%r11)

    # ---------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # ---------------------------------------------------------------
.Lmain_init:
    movq    %rdx, %rbx              # rbx = A (current row start; advances each row)
    movq    %rcx, %r12              # r12 = s cursor (reset each row)
    movq    %r9,  %r11              # r11 = p cursor (reset each row)

.Lrow_loop:
    vbroadcastsd (%r10), %ymm3     # ymm3 = r[i] in all lanes
    vpxor   %xmm0, %xmm0, %xmm0    # ymm0 = q accumulator = 0
    movq    %rdi, %rax              # rax = m elements remaining in this row

    # --- inner loop over j, 4 doubles at a time (aligned not guaranteed) ---
.Linner:
    cmpq    $4, %rax
    jb      .Ltail
    vmovupd (%rbx), %ymm1          # ymm1 = A[i][j..j+3]
    vmovupd (%r11), %ymm2          # ymm2 = p[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm4    # ymm4 = A * p
    vaddpd  %ymm0, %ymm4, %ymm0    # accumulate q
    vmulpd  %ymm3, %ymm1, %ymm1    # ymm1 = A * r[i]
    vmovupd (%r12), %ymm2          # ymm2 = s[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1    # s += A * r[i]
    vmovupd %ymm1, (%r12)
    addq    $32, %rbx
    addq    $32, %r11
    addq    $32, %r12
    subq    $4, %rax
    jmp     .Linner

    # --- scalar tail (1..3 remaining elements) ---
.Ltail:
    testq   %rax, %rax
    jz      .Lrow_end
.Ltail_loop:
    movsd   (%rbx), %xmm1          # xmm1 = A[i][j]
    movsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2           # xmm2 = A[i][j] * r[i]
    mulsd   (%r11), %xmm1          # xmm1 = A[i][j] * p[j]
    addsd   %xmm1, %xmm0           # accumulate q
    movsd   (%r12), %xmm1          # xmm1 = s[j]
    addsd   %xmm2, %xmm1           # s[j] += A[i][j] * r[i]
    movsd   %xmm1, (%r12)
    addq    $8, %rbx
    addq    $8, %r11
    addq    $8, %r12
    decq    %rax
    jnz     .Ltail_loop

    # --- store q[i] (horizontal sum of the 4 accumulator lanes) ---
.Lrow_end:
    vhaddpd %ymm0, %ymm0, %ymm0    # lanes: {l0+l1, l2+l3, l0+l1, l2+l3}
    vhaddpd %xmm0, %xmm0, %xmm0    # lane0 = (l0+l1)+(l2+l3)  [scalar tail part sits in l0]
    vmovsd  %xmm0, (%r8)           # q[i] = sum

    addq    $8,  %r8               # advance q
    addq    $8,  %r10              # advance r
    movq    %rcx, %r12             # reset s cursor
    movq    %r9,  %r11             # reset p cursor
    # rbx already points at the next row (end of previous row)
    decq    %rsi
    jnz     .Lrow_loop

    popq    %r12
    popq    %rbx
    ret
