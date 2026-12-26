/* prefix_sum: Compute prefix sum of an array of long.
 * void prefix_sum(long n, const long *a, long *out)
 */
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl   %r8d, %r8d              # carry = 0

    # Split n into block count (n/4) and remainder (n % 4)
    movq   %rdi, %rcx              # rcx = n
    movq   %rdi, %rax
    shrq   $2, %rax                # rax = n/4
    andq   $3, %rcx                # rcx = n%4

    testq  %rax, %rax
    jz     .Lrem_loop              # if no full blocks, go to remainder

    vpxor  %ymm2, %ymm2, %ymm2     # zero vector for blends
    xorl   %r10d, %r10d            # index i = 0

.Lvec_loop:
    # Load 4 elements: a[i], a[i+1], a[i+2], a[i+3]
    vmovdqu (%rsi,%r10,8), %ymm0   # ymm0 = [a0,a1,a2,a3]

    # --- In-block prefix sum (4 elements) ---
    # Step 1: ymm1 = [0, a0, a1, a2]
    vpermq  $0x93, %ymm0, %ymm1    # ymm1 = [a3,a0,a1,a2]
    vpblendd $0xFC, %ymm1, %ymm2, %ymm1  # zero low 64 bits → [0,a0,a1,a2]
    vpaddq  %ymm1, %ymm0, %ymm0    # ymm0 = [a0, a0+a1, a1+a2, a2+a3] = w

    # Step 2: add shifted-by-2 to complete prefix sum
    vpermq  $0x4E, %ymm0, %ymm3    # ymm3 = [w2, w3, w0, w1]
    vpblendd $0xF0, %ymm3, %ymm2, %ymm3  # zero low 128 bits → [0,0,w0,w1]
    vpaddq  %ymm3, %ymm0, %ymm0    # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Extract total of this block (last element) before adding carry
    vextracti128 $1, %ymm0, %xmm4  # xmm4 = [p2, p3]
    vpextrq  $1, %xmm4, %r9        # r9 = p3

    # Add current carry to all elements of the prefix sum
    vpbroadcastq %r8, %ymm1        # ymm1 = [carry, carry, carry, carry]
    vpaddq   %ymm1, %ymm0, %ymm0   # ymm0 = prefix_sum + carry

    # Store result
    vmovdqu  %ymm0, (%rdx,%r10,8)

    # Update carry for the next block
    addq     %r9, %r8              # carry += p3

    # Advance indices
    addq     $4, %r10
    decq     %rax
    jnz      .Lvec_loop

.Lrem_loop:
    testq  %rcx, %rcx
    jz     .Ldone

.Lrem_inner:
    movq   (%rsi,%r10,8), %rax     # load a[i]
    addq   %rax, %r8               # carry += a[i]
    movq   %r8, (%rdx,%r10,8)      # out[i] = carry
    incq   %r10
    decq   %rcx
    jnz    .Lrem_inner

.Ldone:
    vzeroupper                     # clear upper parts of YMM registers
    ret

.size prefix_sum, .-prefix_sum
