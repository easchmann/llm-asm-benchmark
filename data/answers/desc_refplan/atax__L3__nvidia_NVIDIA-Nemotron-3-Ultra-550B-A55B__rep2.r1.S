.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # r10 = column index j
    # r11 = n rounded down to multiple of 4 (n & -4)
    # rax = row stride in bytes (8*n)

    mov     %rsi, %r11
    and     $-4, %r11                 # r11 = n & -4
    lea     (,%rsi,8), %rax           # rax = 8*n (row stride in bytes)

    # ------------------------------------------------------------
    # Clear y to zero (vector part then scalar part)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    xor     %r10, %r10                # j = 0
.Lclear_y_vec:
    cmp     %r11, %r10
    jge     .Lclear_y_sca
    vmovupd %ymm0, (%r8, %r10, 8)     # store 4 zeros
    add     $4, %r10
    jmp     .Lclear_y_vec

.Lclear_y_sca:
    vxorpd  %xmm0, %xmm0, %xmm0       # xmm0 = 0
    cmp     %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8, %r10, 8)     # store 1 zero
    inc     %r10
    jmp     .Lclear_y_sca

# ------------------------------------------------------------
# Outer loop over rows i = 0 .. m-1
# ------------------------------------------------------------
.Lrow_loop:
    test    %rdi, %rdi
    jz      .Lend

    # ----- Dot product s = A[i,:] * x  (accumulate in ymm1) -----
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = 0
    xor     %r10, %r10                # j = 0

.Ldot_vec:
    cmp     %r11, %r10
    jge     .Ldot_hsum
    vmovupd (%rdx, %r10, 8), %ymm2    # load 4 elements of A row
    vmovupd (%rcx, %r10, 8), %ymm3    # load 4 elements of x
    vmulpd  %ymm3, %ymm2, %ymm2       # multiply
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate
    add     $4, %r10
    jmp     .Ldot_vec

# Horizontal sum of ymm1 -> xmm0
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2     # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1       # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1       # horizontal add (xmm1[0] += xmm1[1])
    vmovapd %xmm1, %xmm0              # scalar sum in xmm0 (copy 128 bits)

# Scalar remainder of dot product
.Ldot_sca:
    cmp     %rsi, %r10
    jge     .Ldot_store
    vmovsd  (%rdx, %r10, 8), %xmm2    # A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm3    # x[j]
    vmulsd  %xmm3, %xmm2, %xmm2       # product
    vaddsd  %xmm2, %xmm0, %xmm0       # accumulate
    inc     %r10
    jmp     .Ldot_sca

.Ldot_store:
    vmovsd  %xmm0, (%r9)              # tmp[i] = s

# ----- y += s * A[i,:]^T  (broadcast s in ymm4) -----
    vbroadcastsd %xmm0, %ymm4         # ymm4 = {s,s,s,s}
    xor     %r10, %r10                # j = 0

.Lupdate_vec:
    cmp     %r11, %r10
    jge     .Lupdate_sca
    vmovupd (%rdx, %r10, 8), %ymm2    # load 4 elements of A row
    vmulpd  %ymm4, %ymm2, %ymm2       # multiply by s
    vmovupd (%r8, %r10, 8), %ymm3     # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3       # add
    vmovupd %ymm3, (%r8, %r10, 8)     # store y[j..j+3]
    add     $4, %r10
    jmp     .Lupdate_vec

.Lupdate_sca:
    cmp     %rsi, %r10
    jge     .Lrow_advance
    vmovsd  (%rdx, %r10, 8), %xmm2    # A[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2       # * s
    vmovsd  (%r8, %r10, 8), %xmm3     # y[j]
    vaddsd  %xmm2, %xmm3, %xmm3       # +
    vmovsd  %xmm3, (%r8, %r10, 8)     # store y[j]
    inc     %r10
    jmp     .Lupdate_sca

.Lrow_advance:
    add     %rax, %rdx                # next row of A
    add     $8, %r9                   # next element of tmp
    dec     %rdi                      # m--
    jnz     .Lrow_loop

.Lend:
    vzeroupper
    ret

.size atax, .-atax
