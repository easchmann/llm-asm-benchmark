# x86-64 AT&T syntax, Linux System V ABI
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
# xmm0 = alpha, xmm1 = beta

.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Return immediately if n == 0
    testq %rdi, %rdi
    jz .Lret

    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    # Compute 8*n for row stride
    movq %rdi, %r11
    shlq $3, %r11          # r11 = 8*n

    # Compute n & -4
    movq %rdi, %rbx        # rbx = n & -4
    andq $-4, %rbx

    # Row index
    xorl %r12d, %r12d      # r12 = i

.Lrow_loop:
    cmpq %rdi, %r12
    jae .Lall_rows_done

    # Clear accumulators
    vpxor %ymm2, %ymm2, %ymm2   # A sum
    vpxor %ymm3, %ymm3, %ymm3   # B sum

    # Number of vector iterations
    movq %rbx, %r14
    shrq $2, %r14            # r14 = (n&-4) / 4

    # Column index
    xorl %r13d, %r13d       # r13 = j

.Lvec_loop:
    testq %r14, %r14
    jz .Lvec_done

    # Load x[j..j+3]
    vmovupd 0(%r8,%r13,8), %ymm4

    # A part
    vmovupd 0(%rsi,%r13,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B part
    vmovupd 0(%rdx,%r13,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r13
    decq %r14
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar
    vextracti128 $1, %ymm2, %xmm6
    vextracti128 $0, %ymm2, %xmm5
    vaddpd %xmm6, %xmm5, %xmm5
    vshufpd $0x1, %xmm5, %xmm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5

    # Reduce ymm3 to scalar
    vextracti128 $1, %ymm3, %xmm7
    vextracti128 $0, %ymm3, %xmm6
    vaddpd %xmm7, %xmm6, %xmm6
    vshufpd $0x1, %xmm6, %xmm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6

    # Scalar tail
    movq %rdi, %rbx
    subq %r13, %rbx         # rbx = n - j (remaining elements)

.Lscalar_tail:
    testq %rbx, %rbx
    jz .Ltail_done

    vmovsd 0(%rsi,%r13,8), %xmm7
    vmulsd 0(%r8,%r13,8), %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5

    vmovsd 0(%rdx,%r13,8), %xmm7
    vmulsd 0(%r8,%r13,8), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6

    incq %r13
    decq %rbx
    jmp .Lscalar_tail

.Ltail_done:
    # Store tmp[i] = A_sum
    vmovsd %xmm5, 0(%rcx,%r12,8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulpd %xmm0, %xmm5, %xmm7
    vmulpd %xmm1, %xmm6, %xmm5
    vaddpd %xmm7, %xmm5, %xmm5

    vmovsd %xmm5, 0(%r9,%r12,8)

    # Advance to next row
    addq %r11, %rsi         # A row advance (r11 still holds 8*n)
    addq %r11, %rdx         # B row advance

    # Increment row index
    incq %r12
    jmp .Lrow_loop

.Lall_rows_done:
    vzeroupper

.Lret:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gesummv, .-gesummv
