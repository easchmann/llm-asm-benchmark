    .text
    .globl trmv
    .type trmv, @function
    .size trmv, . - trmv

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # rdi=n, rsi=L, rdx=x, rcx=y
    # y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

    mov     r8, rdi             # r8 = n
    test    r8, r8
    jle     .done
    xor     r9, r9              # r9 = i = 0

.row_loop:
    # r9 = i, rsi = L, rdx = x, rcx = y, r8 = n

    # Pointer to row i of L: &L[i*n]
    mov     r10, r9
    imul    r10, r8             # r10 = i * n
    lea     r11, [rsi + r10*8]  # r11 = &L[i*n]
    mov     rax, rdx            # rax = x pointer (advancing)

    # Full 8-element vector iterations: (i+1) / 8
    lea     r10, [r9 + 1]
    shr     r10, 3

    vpxor   ymm0, ymm0, ymm0    # accumulator low
    vpxor   ymm1, ymm1, ymm1    # accumulator high
    vpxor   xmm3, xmm3, xmm3    # scalar tail accumulator

    # Vector main loop: 8 doubles per iteration
    test    r10, r10
    jz      .rem
.vec_loop:
    vmulpd  ymm2, (r11), (rax)
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm2, 32(r11), 32(rax)
    vaddpd  ymm1, ymm1, ymm2
    add     r11, 64
    add     rax, 64
    dec     r10
    jnz     .vec_loop

.rem:
    # Remaining elements: (i+1) mod 8
    lea     r10, [r9 + 1]
    and     r10, 7
    test    r10, r10
    jz      .hsum

    # If 4+ remain, process a group of 4
    cmp     r10, 4
    jb      .scalar_tail
    vmulpd  ymm2, (r11), (rax)
    vaddpd  ymm0, ymm0, ymm2
    add     r11, 32
    add     rax, 32
    mov     r10, 3

.scalar_tail:
    test    r10, r10
    jz      .hsum
.tail_loop:
    vmulpd  xmm2, (r11), (rax)
    vaddpd  xmm3, xmm3, xmm2
    add     r11, 8
    add     rax, 8
    dec     r10
    jnz     .tail_loop

.hsum:
    # ymm0 = [w0, w1, w2, w3] (combined partial sums)
    # xmm3 = tail sum
    # Compute w0+w1+w2+w3+tail
    vaddpd  ymm0, ymm0, ymm1        # ymm0 = [w0, w1, w2, w3]
    vextractf128 ymm0, xmm2, $1    # xmm2 = [w2, w3]
    vaddpd  xmm2, xmm2, xmm0       # xmm2 = [w0+w2, w1+w3]
    movhlps xmm2, xmm2             # xmm2 = [w1+w3, w1+w3]
    vaddsd  xmm2, xmm2, xmm0       # xmm2 = [w0+w1+w2+w3, ...]
    vaddsd  xmm2, xmm2, xmm3       # xmm2 = [total, ...]

    # Store y[i]
    movq    (rcx, r9*8), xmm2

    # Next row
    inc     r9
    cmp     r9, r8
    jl      .row_loop

.done:
    ret
