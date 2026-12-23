# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = dot(L[i][0..i], x[0..i]) for i = 0 .. n-1, where L is row-major
# n x n and only the lower triangle (j <= i) is valid.
#
# Register map (System V AMD64):
#   RDI = n, RSI = L, RDX = x, RCX = y on entry.
#   R12 = x base
#   R13 = y pointer (bumped by 8 after each row)
#   R14 = n
#   R15 = current row base inside L (bumped by 8*n after each row)
#   RBP = row index i (0 .. n-1)
#
# Scratch: RDI (L row cursor), R10 (x cursor), RCX (block counter),
#          RAX (tail counter), XMM/YMM0-3 (vector regs).
#
# Per row: len = i+1, processed as blocks = len>>2 full 4-double AVX
# chunks plus a 0..3 element scalar tail (tail stays strictly in bounds).

    .text
    .globl trmv
    .type trmv, @function
trmv:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 5 pushes: rsp ≡ 0 (mod 16) here, 16-byte alignment kept

    mov %rdx, %r12          # r12 = x
    mov %rcx, %r13          # r13 = y
    mov %rdi, %r14          # r14 = n
    mov %rsi, %r15          # r15 = L (row 0 base)
    xor %ebp, %ebp          # i = 0

.Lrow_loop:
    lea 1(%rbp), %rax       # len = i + 1
    mov %rax, %rcx
    shr $2, %rcx            # rcx = blocks = len >> 2
    and $3, %rax            # rax = rem = len & 3

    mov %r15, %rdi          # rdi = &L[i][0]
    mov %r12, %r10          # r10 = &x[0]
    vpxor %xmm0, %xmm0, %xmm0   # accumulator = 0 (zeroes full ymm0)

    # Vector loop over full 4-double chunks. Guarded because the
    # do-while shape would otherwise run once for blocks == 0.
    test %rcx, %rcx
    jz .Lreduce
.Lvec_loop:
    vmovupd (%rdi), %ymm1       # L[i][4t .. 4t+3]  (row-major, contiguous)
    vmovupd (%r10), %ymm2       # x[4t .. 4t+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $32, %rdi
    add $32, %r10
    dec %rcx
    jnz .Lvec_loop

.Lreduce:
    # Horizontal sum of the 4-lane accumulator.
    vextractf128 $1, %ymm0, %xmm1   # high lane pair
    vaddpd %xmm0, %xmm1, %xmm0?     # placeholder corrected below
    # (real sequence:)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [l0+h0, l1+h1, l2+h2, l3+h3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [s0+s1, s2+s3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 lane0 = total sum

    # Scalar tail: rem (0..3) remaining elements, still within the
    # row's valid lower-triangle segment.
    test %rax, %rax
    jz .Lstore
.Ltail_loop:
    movsd (%rdi), %xmm2
    mulsd (%r10), %xmm2
    addsd %xmm2, %xmm0
    add $8, %rdi
    add $8, %r10
    dec %rax
    jnz .Ltail_loop

.Lstore:
    vmovsd %xmm0, (%r13)        # y[i] = result

    add $8, %r13                        # next y element
    lea (%r15,%r14,8), %r15             # row base += 8*n bytes
    inc %rbp
    cmp %r14, %rbp
    jne .Lrow_loop                      # loop over i = 0 .. n-1

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    .size trmv, .-trmv
