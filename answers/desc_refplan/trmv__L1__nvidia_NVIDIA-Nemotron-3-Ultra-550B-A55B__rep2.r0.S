.section .text
.global trmv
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

    mov     r9, rsi             # row_ptr = L
    mov     r10, rdi            # r10 = n
    shl     r10, 3              # stride = n * 8 (bytes per row)
    xor     r8, r8              # i = 0

.outer_loop:
    # Process row i (r8), row pointer in r9
    mov     rax, r8
    inc     rax                 # rax = i + 1
    shr     rax, 2              # rax = (i+1)/4 = number of vector iterations
    xor     r11, r11            # j = 0
    vxorpd  ymm0, ymm0, ymm0    # clear vector accumulator
    vxorpd  xmm3, xmm3, xmm3    # clear scalar accumulator
    test    rax, rax
    jz      .scalar_part        # no vector work if i < 3

.vector_loop:
    vmovupd ymm1, [r9 + r11*8]  # load L[i][j..j+3]
    vmovupd ymm2, [rdx + r11*8] # load x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2    # multiply
    vaddpd  ymm0, ymm0, ymm1    # accumulate
    add     r11, 4              # j += 4
    dec     rax
    jnz     .vector_loop

.scalar_part:
    # r11 = j (first unprocessed column), r8 = i
    cmp     r11, r8
    ja      .reduce_vector      # if j > i, no scalar work

.scalar_loop:
    vmovsd  xmm1, [r9 + r11*8]  # load L[i][j]
    vmovsd  xmm2, [rdx + r11*8] # load x[j]
    vmulsd  xmm1, xmm1, xmm2    # multiply
    vaddsd  xmm3, xmm3, xmm1    # accumulate scalar
    inc     r11                 # j++
    cmp     r11, r8
    jbe     .scalar_loop

.reduce_vector:
    # Horizontal reduction of ymm0 (4 lanes) to scalar in xmm0
    vextractf128 xmm1, ymm0, 1  # high 128 bits
    vaddpd  xmm0, xmm0, xmm1    # add low and high halves -> 2 partial sums
    vhaddpd xmm0, xmm0, xmm0    # add the two partial sums -> total in low 64 bits
    vaddsd  xmm0, xmm0, xmm3    # add scalar remainder
    vmovsd  [rcx + r8*8], xmm0  # store y[i]

    # Advance to next row
    add     r9, r10             # row_ptr += stride
    inc     r8                  # i++
    cmp     r8, rdi
    jne     .outer_loop

    vzeroupper
    ret
