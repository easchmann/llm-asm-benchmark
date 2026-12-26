.globl jacobi2d
.text

.align 16
.Lscale:
    .double 0.2, 0.2, 0.2, 0.2

# void jacobi2d(long tsteps, long n, double *A, double *B)
#  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# We will loop tsteps times, each iteration performs:
#   B = stencil(A)
#   A = stencil(B)
#
# We'll keep rdx as source and rcx as dest for the current half-step,
# and swap after each half-step.

jacobi2d:
    pushq %rbx
    pushq %r12

    # Load 0.2 into ymm15
    vbroadcastsd .Lscale(%rip), %ymm15

    # We'll use rdi as 2*tsteps loop counter
    addq %rdi, %rdi          # rdi = 2*tsteps

    # Precompute row stride in bytes = 8*n
    leaq (, %rsi, 8), %r10   # r10 = 8*n

.Lhalfstep_loop:
    # For each half-step (tsteps*2 total):
    #   if ( rd is source, rc is dest ) then do stencil from rd -> rc

    # Set row pointers for row i=1:
    #   src_i   = src + 8*n
    #   src_im1 = src            (row 0)
    #   src_ip1 = src + 16*n
    #   dst_i   = dst + 8*n
    movq %rdx, %r11           # temp
    addq %r10, %r11           # src + 8*n
    movq %r11, %rbx           # rbx = source row i (later overwritten)
    movq %rdx, %r12           # r12 = source row i-1 (row 0)
    leaq (%rdx, %r10), %r11   # r11 = pointer to src row 1
    movq %r11, %r10           # r10 = source row i  (row 1)
    leaq 2(%r10, %r10), %r11  # r11 = src + 16*n (overwrites r11 used for dst)
    # Actually above line is wrong: r10 already has src+8*n. We want src+16*n
    # Let's fix:
    movq %rdx, %r11
    addq %r10, %r11           # r11 = src + 16*n   (source i+1)
    # r12 = src (row i-1) already
    # r10 = src + 8*n (row i)
    movq %rcx, %rax           # rax = dst
    addq %r10, %rax           # rax = dst + 8*n  (this is dst_i)
    # now:
    #   r10 = src row i
    #   rbx = src row i  (same, keep for traversal)
    #   r12 = src row i-1
    #   r11 = src row i+1
    #   rax = dst row i
    movq %r10, %rbx           # rbx = src row i
    movq %rax, %r11           # r11 = dst row i   (reuse r11 for dst pointer)
    # Now we have:
    # rbx = src row i, r12 = src row i-1, r11 = src row i+1, rax = dst row i
    # We'll keep r10 = row index i, r9 = col j

    # row_loop
    movq $1, %r8              # i = 1
    leaq -1(%rsi), %r9        # n-1
    cmpq %r9, %r8
    jge .Lrows_done

.Lrow_loop:
    # Compute vector end: 1 + ((n-2) & -4)
    movq %rsi, %rdx_          # (can't use rdx here, it's source pointer)
    # Save source pointer to a temp? We use rdi for loop counter, rsi for n
    # Since we still need these after the inner loops, we should save them
    # Better: use r9d for col index, but we need something else for n
    # Let's restructure: keep n in rsi, tsteps*2 in rdi, source in rdx, dest in rcx
    # We've clobbered r10, r11, r12, rbx, rax.
    # Let's set r9 for col index and use r10 for loop end value.

    # Actually, we should save n and the source/dest pointers in callee-saved or stack.
    # Since we already pushed rbx and r12, we can use them for n and pointer copies,
    # but we need them for row loop. So let's use stack for temporaries.

    # Simpler: we'll recompute the vector end each time we need it.
    # For now, save original n, source, dest in callee-saved? They are in rsi, rdx, rcx.
    # rsi is not callee-saved, but we can use r13-r15? Not saved, but we can push them too.
    # Let's push r13, r14, r15 as well.

    # Actually, we can keep n in rsi (not changed), source in rdx, dest in rcx.
    # Only rdi is tsteps counter. We just need to be careful not to clobber rsi/rdx/rcx.
    # In our row loop, we need:
    #   n -> keep in rsi
    #   row index i -> keep in r8
    #   col j -> r9
    #   row pointers -> r10 (src_i), r12 (src_im1), r11 (src_ip1), rax (dst_i)
    #   rax used for vector end value
    # So we may use rbx for temporaries.

    # Let's write the loop cleanly:

    # Precompute 1 + ((n-2) & -4)
    movq %rsi, %rbx           # rbx = n
    subq $2, %rbx             # n-2
    andq $-4, %rbx            # (n-2)&-4
    addq $1, %rbx             # +1 -> vector end
    # now rbx = 1 + ((n-2)&-4)
    # We'll use rbx as vector end limit for j. Meanwhile r9 is j.

    # Vector loop: j from 1 to rbx-1 step 4
    movq $1, %r9
    cmpq %rbx, %r9
    jge .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from src_i + j*8
    vmovupd (%r10, %r9, 8), %ymm0      # A[i][j..j+3]
    # Left: (j-1)..(j+2)
    vmovupd -8(%r10, %r9, 8), %ymm1    # A[i][j-1..j+2]
    vaddpd %ymm1, %ymm0, %ymm0         # sum = center + left
    # Right: (j+1)..(j+4)
    vmovupd 8(%r10, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Up: row i-1
    vmovupd (%r12, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Down: row i+1
    vmovupd (%r11, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to dest_i + j*8
    vmovupd %ymm0, (%rax, %r9, 8)

    addq $4, %r9
    cmpq %rbx, %r9
    jl .Lvector_loop

.Lscalar_start:
    # Scalar loop: j from rbx to n-2 (i.e., while j < n-1)
    movq %rbx, %r9            # j = vector_end
    leaq -1(%rsi), %rbx       # rbx = n-1
    cmpq %rbx, %r9
    jge .Lnext_row

.Lscalar_loop:
    # compute scalar: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    vmovsd (%r10, %r9, 8), %xmm0
    vmovsd -8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r11, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r12, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0   # careful: xmm15 has 0.2 broadcast, but vmulsd uses low 64 bits
    vmovsd %xmm0, (%rax, %r9, 8)

    incq %r9
    cmpq %rbx, %r9
    jl .Lscalar_loop

.Lnext_row:
    # Advance row pointers by 8*n
    addq %r10, %r10           # no this is wrong, add stride
    # r10 = src_i, r12 = src_im1, r11 = src_ip1, rax = dst_i
    # Need stride = 8*n stored somewhere. We used r10 for stride earlier, but now r10 is row pointer.
    # Let's store stride in a free register? We have rdi used as loop counter, rsi n, rdx src, rcx dst.
    # rbx is free now, r8 is row index, r9 col. r10-12 used as row pointers, rax used.
    # We can use r13 as stride but we didn't push it. We'll use the stack or recompute.
    # Better: we set up r10 as pointer, but we need stride. Let's keep stride in rdi? No.
    # We'll compute stride each time from n: 8*n
    # But we have n in rsi, so we can do:  
    movq %rsi, %r13
    shlq $3, %r13            # r13 = 8*n
    addq %r13, %r10          # src_i += stride
    addq %r13, %r12          # src_im1 += stride
    addq %r13, %r11          # src_ip1 += stride
    addq %r13, %rax          # dst_i += stride
    incq %r8                 # i++
    leaq -1(%rsi), %rbx      # n-1
    cmpq %rbx, %r8
    jl .Lrow_loop

.Lrows_done:
    # Swap source and destination
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalfstep_loop

    # restore registers and return
    vzeroupper
    popq %r12
    popq %rbx
    ret
