.section .text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # Registers:
    # rdi: n (preserved)
    # rsi: base pointer of L
    # rdx: base pointer of x
    # rcx: base pointer of y
    # r8:  row index i
    # r9:  current row pointer (L + i*n)
    # r10: row stride in bytes (n*8)
    # r11: column index j (inner loop)
    # rax: temporary for vector iteration count
    # ymm0: vector accumulator (4 partial sums)
    # ymm1, ymm2: temporaries for loads and multiply
    # xmm3: scalar accumulator for remainder

    mov     %rsi, %r9             # row_ptr = L
    mov     %rdi, %r10            # r10 = n
    shl     $3, %r10              # stride = n * 8 (bytes per row)
    xor     %r8, %r8              # i = 0

.outer_loop:
    # Process row i (r8), row pointer in r9
    mov     %r8, %rax
    inc     %rax                  # rax = i + 1
    shr     $2, %rax              # rax = (i+1)/4 = number of vector iterations
    xor     %r11, %r11            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # clear vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3   # clear scalar accumulator
    test    %rax, %rax
    jz      .scalar_part          # no vector work if i < 3

.vector_loop:
    vmovupd (%r9,%r11,8), %ymm1   # load L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2  # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %r11              # j += 4
    dec     %rax
    jnz     .vector_loop

.scalar_part:
    # r11 = j (first unprocessed column), r8 = i
    cmp     %r8, %r11
    ja      .reduce_vector        # if j > i, no scalar work

.scalar_loop:
    vmovsd  (%r9,%r11,8), %xmm1   # load L[i][j]
    vmovsd  (%rdx,%r11,8), %xmm2  # load x[j]
    vmulsd  %xmm2, %xmm1, %xmm1   # multiply
    vaddsd  %xmm1, %xmm3, %xmm3   # accumulate scalar
    inc     %r11                  # j++
    cmp     %r8, %r11
    jbe     .scalar_loop

.reduce_vector:
    # Horizontal reduction of ymm0 (4 lanes) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1 # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # add low and high halves -> 2 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0   # add the two partial sums -> total in low 64 bits
    vaddsd  %xmm3, %xmm0, %xmm0   # add scalar remainder
    vmovsd  %xmm0, (%rcx,%r8,8)   # store y[i]

    # Advance to next row
    add     %r10, %r9             # row_ptr += stride
    inc     %r8                   # i++
    cmp     %rdi, %r8
    jne     .outer_loop

    vzeroupper
    ret
