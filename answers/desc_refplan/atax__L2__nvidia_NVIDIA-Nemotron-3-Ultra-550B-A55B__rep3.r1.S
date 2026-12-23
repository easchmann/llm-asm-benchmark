.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m (rows)
    # rsi = n (cols)
    # rdx = A (matrix, row-major)
    # rcx = x (input vector)
    # r8  = y (output vector)
    # r9  = tmp (scratch vector, length m)

    # Compute row stride in bytes: 8 * n
    mov %rsi, %rax
    shl $3, %rax              # rax = 8 * n

    # n_vec = n rounded down to multiple of 4
    mov %rsi, %r11
    and $-4, %r11             # r11 = n & -4

    # Zero vector register
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0

    # Clear y vector
    xor %r10, %r10            # j = 0
.Lclear_vec:
    cmp %r11, %r10
    jge .Lclear_scalar
    vmovupd %ymm0, (%r8, %r10, 8)
    add $4, %r10
    jmp .Lclear_vec

.Lclear_scalar:
    cmp %rsi, %r10
    jge .Lclear_done
    vmovsd %xmm0, (%r8, %r10, 8)
    inc %r10
    jmp .Lclear_scalar

.Lclear_done:
    # Exit early if m == 0 (though m >= 1 per spec)
    test %rdi, %rdi
    jz .Lend

    # rdx = current row of A (starts at A)
    # r9  = current element of tmp (starts at tmp)
    # rcx = x
    # r8  = y

.Lrow_loop:
    # Dot product: s = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1    # accumulator = 0
    xor %r10, %r10                # j = 0

.Ldot_vec:
    cmp %r11, %r10
    jge .Ldot_scalar
    vmovupd (%rdx, %r10, 8), %ymm2        # load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm3        # load x[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm2            # ymm2 = A * x
    vaddpd %ymm2, %ymm1, %ymm1            # acc += ymm2
    add $4, %r10
    jmp .Ldot_vec

.Ldot_scalar:
    cmp %rsi, %r10
    jge .Ldot_hsum
    vmovsd (%rdx, %r10, 8), %xmm2         # load A[i][j]
    vmovsd (%rcx, %r10, 8), %xmm3         # load x[j]
    vmulsd %xmm2, %xmm3, %xmm2            # xmm2 = A * x
    vaddsd %xmm2, %xmm1, %xmm1            # acc (low 64 of ymm1) += xmm2
    inc %r10
    jmp .Ldot_scalar

.Ldot_hsum:
    # Horizontal sum of ymm1 -> xmm0
    # ymm1 has 4 lanes: [p0, p1, p2, p3]
    vextractf128 $1, %ymm1, %xmm2         # xmm2 = high 128 bits (p2, p3)
    vaddpd %xmm2, %xmm1, %xmm1            # xmm1 = [p0+p2, p1+p3]
    vmovapd %xmm1, %xmm2
    vshufpd $1, %xmm1, %xmm1, %xmm2       # xmm2 = [p1+p3, p0+p2]
    vaddpd %xmm2, %xmm1, %xmm1            # xmm1 = [sum, sum] where sum = p0+p1+p2+p3
    vmovapd %xmm1, %xmm0                  # xmm0 = s (low 64 bits = sum)
    vmovsd %xmm0, (%r9)                   # store s to tmp[i]
    vbroadcastsd %xmm0, %ymm3             # ymm3 = broadcast(s) for vector update

    # Update y: y[j] += A[i][j] * s
    xor %r10, %r10                # j = 0

.Lupdate_vec:
    cmp %r11, %r10
    jge .Lupdate_scalar
    vmovupd (%rdx, %r10, 8), %ymm1        # load A[i][j..j+3]
    vmulpd %ymm3, %ymm1, %ymm1            # ymm1 = A * s
    vmovupd (%r8, %r10, 8), %ymm2         # load y[j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1            # ymm1 += y
    vmovupd %ymm1, (%r8, %r10, 8)         # store y[j..j+3]
    add $4, %r10
    jmp .Lupdate_vec

.Lupdate_scalar:
    cmp %rsi, %r10
    jge .Lupdate_done
    vmovsd (%rdx, %r10, 8), %xmm1         # load A[i][j]
    vmulsd %xmm0, %xmm1, %xmm1            # xmm1 = A * s
    vmovsd (%r8, %r10, 8), %xmm2          # load y[j]
    vaddsd %xmm2, %xmm1, %xmm1            # xmm1 += y
    vmovsd %xmm1, (%r8, %r10, 8)          # store y[j]
    inc %r10
    jmp .Lupdate_scalar

.Lupdate_done:
    # Advance to next row
    add %rax, %rdx            # rdx += 8*n (next row)
    add $8, %r9               # r9 += 8 (next tmp slot)
    dec %rdi                  # m--
    jnz .Lrow_loop

.Lend:
    vzeroupper
    ret
.size atax, .-atax
