# x86-64 AT&T syntax, Linux System V ABI
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)

.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    # Return immediately if n == 0 (though n >= 1 per spec, be safe)
    testq %rdi, %rdi
    jz .Lret

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register allocation:
    # r12 = A base
    # r13 = B base
    # r14 = tmp base
    # r15 = y base
    # rbx = row index i
    # r11 = row stride (8*n)
    # r10 = n & -4 (largest multiple of 4 <= n)
    # r8 = x (kept, caller-saved but we don't modify it)
    # rdi = n (kept)

    movq %rsi, %r12        # A
    movq %rdx, %r13        # B
    movq %rcx, %r14        # tmp
    movq %r9, %r15         # y

    # Compute 8*n for row stride in r11
    movq %rdi, %r11
    shlq $3, %r11          # r11 = 8*n

    # Compute n & -4 in r10
    movq %rdi, %r10
    andq $-4, %r10         # r10 = n & -4

    # Row index
    xorl %ebx, %ebx

.Lrow_loop:
    cmpq $%rdi, %rbx
    jae .Lall_rows_done

    # Clear accumulators for this row
    vpxor %ymm2, %ymm2, %ymm2   # A sum accumulator
    vpxor %ymm3, %ymm3, %ymm3   # B sum accumulator

    # Vector part: process 4 doubles at a time
    # Number of vector iterations = (n & -4) / 4
    movq %r10, %r11_temp     # We'll use a temporary register... actually let's use rax
    # Wait, r11 is already used for stride. Let me use rax for the loop counter.
    
    # Let me restructure: use rax for the vector loop counter
    movq %r10, %rax
    shrq $2, %rax            # rax = (n&-4) / 4 = number of vector iterations

    # Column index j in rdx (in elements, starting at 0)
    xorl %edx, %edx

.Lvec_loop:
    testq %rax, %rax
    jz .Lvec_done

    # Load x[j..j+3] from r8 + 8*j
    vmovupd 0(%r8,%rdx,8), %ymm4

    # Load A row elements A[i][j..j+3]
    vmovupd 0(%r12,%rdx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Load B row elements B[i][j..j+3]
    vmovupd 0(%r13,%rdx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    # Advance: j += 4, remaining -= 1
    addq $4, %rdx
    decq %rax
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (A sum) to scalar in xmm5
    vextracti128 $1, %ymm2, %xmm6
    vextracti128 $0, %ymm2, %xmm5
    vaddpd %xmm6, %xmm5, %xmm5     # xmm5 = [a0+a2, a1+a3]
    vshufpd $0x1, %xmm5, %xmm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5     # xmm5[63:0] = A_sum

    # Reduce ymm3 (B sum) to scalar in xmm6
    vextracti128 $1, %ymm3, %xmm7
    vextracti128 $0, %ymm3, %xmm6
    vaddpd %xmm7, %xmm6, %xmm6     # xmm6 = [b0+b2, b1+b3]
    vshufpd $0x1, %xmm6, %xmm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6     # xmm6[63:0] = B_sum

    # Now: xmm5 = A_sum, xmm6 = B_sum
    # rdx = number of elements processed in vector part (= n & -4)

    # Scalar tail: process remaining (n - (n&-4)) elements
    movq %rdi, %r11          # r11 = n
    subq %rdx, %r11          # r11 = n - (n&-4) = n%4 (number of remaining elements)

.Lscalar_tail:
    testq %r11, %r11
    jz .Ltail_done

    # offset = 8 * rdx
    vmovsd 0(%r12,%rdx,8), %xmm7   # A[i][j]
    vmulsd 0(%r8,%rdx,8), %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5     # A_sum += A[i][j]*x[j]

    vmovsd 0(%r13,%rdx,8), %xmm7   # B[i][j]
    vmulsd 0(%r8,%rdx,8), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6     # B_sum += B[i][j]*x[j]

    incq %rdx
    decq %r11
    jmp .Lscalar_tail

.Ltail_done:
    # Now: xmm5 = A_sum, xmm6 = B_sum
    # Store tmp[i] = A_sum
    vmovsd %xmm5, 0(%r14,%rbx,8)

    # Compute y[i] = alpha * A_sum + beta * B_sum
    # alpha in xmm0, beta in xmm1
    vmulpd %xmm0, %xmm5, %xmm7     # xmm7 = alpha * A_sum
    vmulpd %xmm1, %xmm6, %xmm5     # xmm5 = beta * B_sum
    vaddpd %xmm7, %xmm5, %xmm5     # xmm5 = alpha*A_sum + beta*B_sum

    # Store y[i]
    vmovsd %xmm5, 0(%r15,%rbx,8)

    # Advance row pointers by 8*n
    addq %r11, %r12        # Wait, r11 was used for n%4. Let me recompute.
    # Actually, r11 was set to n%4 in the scalar tail. I need the row stride.
    # Let me use a different approach. The row stride is 8*n which I computed earlier.
    # Let me recompute or save it.

    # I'll just recompute: 8*n = 8 * rdi
    movq %rdi, %r11
    shlq $3, %r11
    addq %r11, %r12        # A row advance
    addq %r11, %r13        # B row advance

    # Increment row index
    incq %rbx
    jmp .Lrow_loop

.Lall_rows_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lret:
    vzeroupper
    ret

.size gesummv, .-gesummv
