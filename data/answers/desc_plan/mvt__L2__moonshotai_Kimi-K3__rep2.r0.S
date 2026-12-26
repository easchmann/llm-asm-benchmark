# mvt: x1 = x1 + A*y_1,  x2 = x2 + A^T*y_2   (doubles, row-major A)
#
# SysV AMD64 argument registers:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register map inside the function:
#   rbx = 8*n            (row byte length / A row stride)   [callee-saved]
#   r12 = i (row index)                                   [callee-saved]
#   r10 = 8*(n & -4)     (byte bound of vector inner loop)
#   r11 = t (byte offset within a row)
#   rax = pointer to current A row (A + 8*n*i)
#   ymm0 = 4-lane dot-product accumulator (x1 part)
#   xmm1 = scalar-remainder accumulator (x1 part)
#   ymm3 = y_2[i] broadcast (low lane used by scalar loop)
#   ymm4/xmm4 = A chunk / A[i][j]
#   ymm5 = y_1 chunk then product
#   ymm6/xmm6 = x2 chunk
#   ymm7/xmm7 = product for x2 update
#   xmm2 = horizontal-sum temporary

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rbx
    shlq    $3, %rbx                    # rbx  = 8*n
    movq    %rbx, %r10
    andq    $-32, %r10                  # r10  = 8*(n & -4)

    movq    %r9, %rax                   # rax  = &A[0][0]
    xorl    %r12d, %r12d                # i = 0

.Louter_loop:
    cmpq    %rdi, %r12                  # while (i < n), n >= 1 so signed is fine
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0         # dot-product accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1         # scalar-remainder accumulator = 0
    vbroadcastsd (%r8,%r12,8), %ymm3    # ymm3 = y_2[i] in all 4 lanes

    xorl    %r11d, %r11d                # t = 0

# ---- vector part: 4 doubles per iteration, j = 0 .. (n & -4) - 1 ----
.Lvec_loop:
    cmpq    %r10, %r11
    jge     .Lscalar_loop

    vmovupd (%rax,%r11), %ymm4          # A[i][j..j+3]

    vmovupd (%rcx,%r11), %ymm5          # y_1[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0         # acc += A[i][j..j+3] * y_1[j..j+3]

    vmovupd (%rdx,%r11), %ymm6          # x2[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm7         # A[i][j..j+3] * y_2[i]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%r11)          # x2[j..j+3] += A[i][j..j+3] * y_2[i]

    addq    $32, %r11
    jmp     .Lvec_loop

# ---- scalar remainder: last n % 4 elements of the row ----
.Lscalar_loop:
    cmpq    %rbx, %r11
    jge     .Lrow_end

    vmovsd  (%rax,%r11), %xmm4          # A[i][j]

    vmovsd  (%rdx,%r11), %xmm6          # x2[j]
    vmulsd  %xmm3, %xmm4, %xmm7         # A[i][j] * y_2[i]  (low lane of ymm3)
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%r11)          # x2[j] += A[i][j] * y_2[i]

    vmulsd  (%rcx,%r11), %xmm4, %xmm4   # A[i][j] * y_1[j]
    vaddsd  %xmm4, %xmm1, %xmm1         # scalar acc

    addq    $8, %r11
    jmp     .Lscalar_loop

# ---- row epilogue: x1[i] += horizontal_sum(ymm0) + xmm1 ----
.Lrow_end:
    vextractf128 $1, %ymm0, %xmm2       # xmm2 = high 128 bits of acc
    vaddpd  %xmm2, %xmm0, %xmm0         # lanes: 0+2, 1+3
    vunpckhpd %xmm0, %xmm0, %xmm2       # xmm2.low = xmm0.high
    vaddsd  %xmm2, %xmm0, %xmm0         # xmm0.low = full dot product

    vaddsd  %xmm1, %xmm0, %xmm0             # add scalar-remainder sum
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0     # add old x1[i]
    vmovsd  %xmm0, (%rsi,%r12,8)            # x1[i] = old + dot

    addq    %rbx, %rax                  # next row of A
    incq    %r12
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
