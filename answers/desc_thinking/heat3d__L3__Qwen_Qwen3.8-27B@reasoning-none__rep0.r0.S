    .text
    .globl heat3d
    .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B
#
# Memory layout: A and B are n x n x n arrays, last index fastest.
# Element (i, j, k) is at index (i*n + j)*n + k.
# We iterate over interior points: 1 <= i,j,k <= n-2.
#
# The update formula for one pass (from src to dst):
#   dst[i][j][k] = src[i][j][k] + 0.125 * (
#       (src[i-1][j][k] - 2*src[i][j][k] + src[i+1][j][k]) +
#       (src[i][j-1][k] - 2*src[i][j][k] + src[i][j+1][k]) +
#       (src[i][j][k-1] - 2*src[i][j][k] + src[i][j][k+1])
#   )
#
# Which simplifies to:
#   dst[i][j][k] = src[i][j][k] + 0.125 * (
#       src[i-1][j][k] + src[i+1][j][k] +
#       src[i][j-1][k] + src[i][j+1][k] +
#       src[i][j][k-1] + src[i][j][k+1] -
#       6 * src[i][j][k]
#   )
#
# Boundary elements are unchanged.

    .section .rodata
    .align 8
Lconst_0125:
    .quad 0.125

    .text
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %rbx
    pushq   %rax

    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Precompute n*n and n*8 (in doubles)
    # We need offsets in terms of doubles.
    # n is a long, so n doubles = n * 8 bytes.
    # Let's work with indices in terms of number of doubles.

    # n2 = n * n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # rbx = n*n

    # n3 = n*n*n
    movq    %rbx, %rax
    imulq   %r13, %rax
    # We may not need n3 explicitly.

    # Main loop over tsteps
    testq   %r12, %r12
    jle     .Ldone

.Louter_loop:
    # First half: A -> B
    movq    %r14, %r9       # r9 = src = A
    movq    %r15, %r10      # r10 = dst = B
    call    .Ldo_pass

    # Second half: B -> A
    movq    %r15, %r9       # r9 = src = B
    movq    %r14, %r10      # r10 = dst = A
    call    .Ldo_pass

    decq    %r12
    jg      .Louter_loop

.Ldone:
    popq    %rax
    popq    %rbx
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Ldo_pass:
    # r9 = src pointer (base)
    # r10 = dst pointer (base)
    # r13 = n
    # rbx = n*n
    # We need to iterate over all interior points (i, j, k) where 1<=i,j,k<=n-2.
    #
    # For each interior point, we need to read 7 values from src and write 1 to dst.
    #
    # Layout: index = (i*n + j)*n + k = i*n^2 + j*n + k
    #
    # Neighbors:
    #   src[i-1][j][k]: offset = -n^2 from current
    #   src[i+1][j][k]: offset = +n^2
    #   src[i][j-1][k]: offset = -n
    #   src[i][j+1][k]: offset = +n
    #   src[i][j][k-1]: offset = -1
    #   src[i][j][k+1]: offset = +1
    #   src[i][j][k]:   offset = 0
    #
    # dst[i][j][k]: same indexing in dst.
    #
    # We'll iterate i from 1 to n-2, j from 1 to n-2, k from 1 to n-2.
    #
    # To avoid boundary issues, we iterate over interior points.
    #
    # Let's compute the base offset for i=1, j=1, k=1:
    #   index = 1*n^2 + 1*n + 1
    #
    # We'll use a triple nested loop.

    # Load constant 0.125
    movsd   Lconst_0125(%rip), %xmm0

    # Set up loop counters
    # i goes from 1 to n-2
    movq    $1, %r11         # i = 1
    movq    %r13, %rax
    leaq    -2(%rax), %rax   # rax = n-2

    .Lloop_i:
        # j goes from 1 to n-2
        movq    $1, %r8
        # Need another register for j counter and limit
        # Let's use %rcx for j counter (saved? No, we need to save rcx)
        # Actually, we saved r9, r10, r11, r12, r13, r14, r15, rbx, rbp, rax.
        # We can use rcx, rdx, rsi, rdi carefully but they're clobbered by callee-saved?
        # No, rdi, rsi, rdx, rcx are caller-saved. We can use them freely.
        # Let me re-think register usage.

        # Saved: r12, r13, r14, r15, r11, r10, r9, rbx, rax, rbp
        # Available caller-saved: rdi, rsi, rdx, rcx, r8, r9, r10, r11 (but r9,r10,r11 are used)
        # Let's use:
        #   r9 = src base
        #   r10 = dst base
        #   r13 = n
        #   rbx = n*n
        #   r11 = i counter
        #   %rax = n-2 (limit for i, j, k)
        #   We need j counter, k counter, and a few temporaries.
        #   Let's use:
        #     r12 = j counter? No, r12 is tsteps. 
        #     Actually r12 was saved but we're inside .Ldo_pass which is called from the main loop.
        #     The caller saved r12. So r12 still holds tsteps? No, the caller saved it on stack.
        #     We can use r12, r14, r15 too since they're saved.
        
        # Let me restart with cleaner register allocation.
        # In .Ldo_pass:
        #   r9  = src base
        #   r10 = dst base
        #   r13 = n
        #   rbx = n*n
        #   rax = n-2 (limit)
        #   r11 = i (loop var)
        #   We'll use:
        #     r12 = j (loop var) -- r12 is callee-saved and was saved by caller, so safe to clobber
        #     r14 = k (loop var) -- similarly safe
        #     r15 = temp for current src offset computation? 
        #     rdi, rsi, rdx, rcx = free temp registers

        # Actually, let's simplify. We'll compute the linear index for each point.
        # For point (i, j, k), index = i*rbx + j*r13 + k
        #
        # We'll iterate k innermost.

        movq    $1, %r12      # j = 1

        .Lloop_j:
            movq    $1, %r14    # k = 1

            # Compute base offset for i, j: i*n^2 + j*n
            movq    %r11, %rax
            imulq   %rbx, %rax    # rax = i * n^2
            movq    %r12, %rcx
            imulq   %r13, %rcx    # rcx = j * n
            addq    %rax, %rcx    # rcx = i*n^2 + j*n

            .Lloop_k:
                # Current index = rcx + k
                movq    %rcx, %rax
                addq    %r14, %rax    # rax = linear index for (i,j,k)

                # Source pointer: src + rax*8
                leaq    (%r9,%rax,8), %r8   # r8 = &src[i][j][k]
                # Destination pointer: dst + rax*8
                leaq    (%r10,%rax,8), %r15 # r15 = &dst[i][j][k]

                # Load center
                movsd   0(%r8), %xmm1     # xmm1 = src[i][j][k]

                # Load neighbors
                # src[i-1][j][k]: rax - rbx
                movq    %rax, %rcx
                subq    %rbx, %rcx
                movsd   (%r9,%rcx,8), %xmm2  # xmm2 = src[i-1][j][k]

                # src[i+1][j][k]: rax + rbx
                movq    %rax, %rcx
                addq    %rbx, %rcx
                movsd   (%r9,%rcx,8), %xmm3  # xmm3 = src[i+1][j][k]

                # src[i][j-1][k]: rax - r13
                movq    %rax, %rcx
                subq    %r13, %rcx
                movsd   (%r9,%rcx,8), %xmm4  # xmm4 = src[i][j-1][k]

                # src[i][j+1][k]: rax + r13
                movq    %rax, %rcx
                addq    %r13, %rcx
                movsd   (%r9,%rcx,8), %xmm5  # xmm5 = src[i][j+1][k]

                # src[i][j][k-1]: rax - 1
                movq    %rax, %rcx
                subq    $1, %rcx
                movsd   (%r9,%rcx,8), %xmm6  # xmm6 = src[i][j][k-1]

                # src[i][j][k+1]: rax + 1
                movq    %rax, %rcx
                addq    $1, %rcx
                movsd   (%r9,%rcx,8), %xmm7  # xmm7 = src[i][j][k+1]

                # Compute: sum = src[i-1][j][k] + src[i+1][j][k] + src[i][j-1][k] + src[i][j+1][k] + src[i][j][k-1] + src[i][j][k+1] - 6*src[i][j][k]
                
                # First, compute -6 * center
                # xmm0 holds 0.125, we need a separate constant for 6.0
                # Let's use a different approach. Compute the Laplacian sum first.
                
                # sum_neighbors = xmm2 + xmm3 + xmm4 + xmm5 + xmm6 + xmm7
                addsd   %xmm3, %xmm2    # xmm2 = src[i-1] + src[i+1]
                addsd   %xmm5, %xmm4    # xmm4 = src[j-1] + src[j+1]
                addsd   %xmm7, %xmm6    # xmm6 = src[k-1] + src[k+1]
                addsd   %xmm4, %xmm2    # xmm2 = sum of i and j neighbors
                addsd   %xmm6, %xmm2    # xmm2 = sum of all 6 neighbors
                
                # Now compute: result = center + 0.125 * (neighbors - 6*center)
                # = center + 0.125*neighbors - 0.75*center
                # = 0.25*center + 0.125*neighbors
                
                # Let's verify: center + 0.125*(neighbors - 6*center) = center + 0.125*neighbors - 0.75*center = 0.25*center + 0.125*neighbors
                # Yes! So result = 0.25 * center + 0.125 * neighbors_sum
                
                # We have xmm0 = 0.125, xmm1 = center, xmm2 = neighbors_sum
                
                # Compute 0.125 * neighbors_sum
                mulsd   %xmm0, %xmm2    # xmm2 = 0.125 * neighbors_sum
                
                # Compute 0.25 * center
                # 0.25 = 0.125 * 2, or we can shift the exponent.
                # Easier: compute 0.25 as a constant, or note that 0.25 = 2 * 0.125.
                # Let's use: 0.25 * center = (0.125 * center) * 2
                # Or just: multiply center by 0.25 directly.
                # Let's load 0.25.
                
                # Alternative: result = center + 0.125*(neighbors_sum - 6*center)
                # Let's stick with the original formula to avoid extra constants.
                
                # Actually, let me just use the simplified form: 0.25*center + 0.125*neighbors_sum
                # Load 0.25
                movsd   Lconst_025(%rip), %xmm3
                mulsd   %xmm1, %xmm3    # xmm3 = 0.25 * center
                
                addsd   %xmm2, %xmm3    # xmm3 = result
                
                movsd   %xmm3, (%r15)   # store to dst[i][j][k]
                
                # Increment k
                incq    %r14
                cmpq    %rax, %r14
                jle     .Lloop_k

            # Increment j
            incq    %r12
            cmpq    %rax, %r12
            jle     .Lloop_j

        # Increment i
        incq    %r11
        cmpq    %rax, %r11
        jle     .Lloop_i

    ret

    .section .rodata
    .align 8
Lconst_025:
    .quad 0.25

    .size heat3d, .-heat3d
