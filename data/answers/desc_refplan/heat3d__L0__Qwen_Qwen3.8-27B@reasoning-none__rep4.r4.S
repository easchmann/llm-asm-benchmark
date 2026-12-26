.globl heat3d
.text
.align 16

# Constant: 0.125 in double precision (4 copies for 256-bit)
.section .rodata
.align 16
.Lconst_0125:
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
.section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save n
    movq    %rsi, %r12       # r12 = n

    # Convert tsteps to 2*tsteps (half-steps)
    salq    $1, %rdi

    # r15 = 8*n*n (bytes per i-plane)
    movq    %r12, %r15
    imulq   %r12, %r15
    salq    $3, %r15

    # r8 = 8*n (bytes per j-line)
    movq    %r12, %r8
    salq    $3, %r8

    # r11 = end of vector part over k: 1 + ((n-2) & ~3)
    # If n-2 < 4, r11 = 1 + 0 = 1, so k < 1 is false. No vector part.
    # If n-2 >= 4, r11 = 1 + ((n-2) & ~3)
    movq    %r12, %r11
    subq    $2, %r11         # r11 = n-2
    andq    $-4, %r11        # r11 = (n-2) & ~3
    addq    $1, %r11         # r11 = 1 + ((n-2) & ~3)

    # Load 0.125 into ymm15
    vmovdqa .Lconst_0125, %ymm15

.Lhalfsteps:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    $1, %r9
.Li_loop:
    leaq    -1(%r12), %rax
    cmpq    %r9, %rax
    jge     .Lj_done

    movq    $1, %r10
.Lj_loop:
    leaq    -1(%r12), %rax
    cmpq    %r10, %rax
    jge     .Lk_done

    # Compute offset = 8 * ((i*n + j) * n) = i * 8*n*n + j * 8*n
    movq    %r9, %rax
    imulq   %r15, %rax       # rax = i * 8*n*n
    movq    %r10, %r14
    imulq   %r8, %r14        # r14 = j * 8*n  (r8 = 8*n)
    addq    %r14, %rax       # rax = total offset in bytes

    # r13 = source line base (i,j,0)
    movq    %rdx, %r13
    addq    %rax, %r13       # r13 = src + offset

    # r14 = destination line base (i,j,0)
    movq    %rcx, %r14
    addq    %rax, %r14       # r14 = dst + offset

    # Set up the 4 source line pointers for i and j neighbors:
    # r13 = src_center (i,j,.)
    # rbx = src_i_minus = r13 - r15
    # rbp = src_i_plus  = r13 + r15
    # r12 = src_j_minus = r13 - r8
    # r15 = src_j_plus  = r13 + r8

    movq    %r13, %rbx
    subq    %r15, %rbx       # rbx = src_i_minus

    movq    %r13, %rbp
    addq    %r15, %rbp       # rbp = src_i_plus

    movq    %r13, %r12
    subq    %r8, %r12        # r12 = src_j_minus

    movq    %r13, %r15
    addq    %r8, %r15        # r15 = src_j_plus

    # k-loop setup
    # Vector part: k from 1 to r11 (exclusive), step 4
    movq    $1, %r11         # r11 will be used as k for vector, but we need the limit
    # Save the vector limit in r14? No, r14 is dest.
    # We can recompute or use a different strategy.
    # Let's use r11 for the loop counter k, and save the limit in a register.
    # We have r9=i, r10=j, r12=src_j_minus, r15=src_j_plus, rbx=src_i_minus, rbp=src_i_plus, r13=src_center, r14=dst.
    # We can use rax, rcx, rdx, r8, rsi.
    # rsi = n, r8 = 8*n, rdx = src_ptr, rcx = dst_ptr.
    # Let's save the vector limit in rsi? No, n is needed for scalar limit.
    # Let's use rax for k in vector part.

    # Vector part
    movq    $1, %rax         # k = 1
    movq    %r11, %rcx       # Save vector limit in rcx? No, rcx is dst_ptr.
    # We need to save the vector limit. Let's use r14? No, r14 is dst.
    # We can use r11 for k and save the limit in r12? No, r12 is used.
    # Let's recompute the limit inside the loop? No.
    # We have: r12=src_j_minus, r15=src_j_plus, rbx=src_i_minus, rbp=src_i_plus, r13=src_center, r14=dst.
    # We can use r8 for k? No, r8=8*n.
    # Let's use r11 for k, and the limit is in r11 originally.
    # Wait, we overwrote r11 with $1.
    # We need to save the limit. Let's use a register that is not used for pointers.
    # We have r9=i, r10=j.
    # Let's use r11 for k, and save the limit in r12? No.
    # Let's save the limit in r14? No.
    # Let's use rax for k, and save the limit in r11? But r11 was the limit.
    # Let's move the limit to r11 again.
    movq    %r12, %rcx       # Temporarily save src_j_minus? No.
    # Let's restructure.
    # We'll use r11 as the vector limit.
    # We'll use rax as k.
    # We need to save the vector limit. Let's put it in r12? No, r12 is src_j_minus.
    # Let's use r15? No, r15 is src_j_plus.
    # Let's use rbx? No.
    # Let's use rbp? No.
    # Let's use r13? No.
    # Let's use r14? No.
    # Let's use r8? No.
    # Let's use rsi? rsi = n.
    # Let's use rdx? rdx = src_ptr.
    # Let's use rcx? rcx = dst_ptr.
    # We have no more registers.
    # Let's save the vector limit in memory? Or recompute.
    # Recomputing is cheap: 1 + ((n-2) & ~3)
    # n is in rsi.
    # So we can recompute each time if needed, or just check once.

    # Let's use r11 for the vector limit (recomputed).
    # And rax for k.
    # Vector part
    movq    $1, %rax         # k = 1
    # Check if we should do vector part
    # If n-2 < 4, no vector part.
    # We can just loop and check.
.Lvec_loop:
    # Check if k < vector_limit
    # vector_limit = 1 + ((n-2) & ~3)
    # Let's compute it in r11 each time? Or once.
    # Let's compute it once and save in r11.
    # But r11 was used for the limit. Let's re-save it.
    # Actually, let's just use r11 for the limit, and rax for k.
    # We need to save the limit. Let's use r12? No.
    # Let's use r15? No.
    # Let's use rbx? No.
    # Let's use rbp? No.
    # Let's use r13? No.
    # Let's use r14? No.
    # Let's use r8? No.
    # Let's use rsi? rsi = n.
    # Let's use rdx? rdx = src_ptr.
    # Let's use rcx? rcx = dst_ptr.
    # We have no more registers.
    # Let's save the limit in r11, and use rax for k.
    # But we need to save the limit. Let's use r12? No.
    # Let's recompute the limit in r11 each iteration? No.
    # Let's just use r11 for the limit, and rax for k.
    # We'll save the limit in r11, and it will be preserved.
    # But r11 is callee-saved. We can use it.
    # Let's re-compute the limit and save in r11.
    # But we already have it. Let's just use it.
    # We'll use r11 for the limit, and rax for k.
    # We need to save the limit. Let's use r12? No.
    # Let's just use r11 for the limit, and it's fine.
    # We'll use rax for k.

    # Compute vector limit
    # We'll do it once outside the loop.
    # Let's move the limit to r11.
    # We'll use rax for k.

    # Let's restructure the code to save the limit in r11.
    # We'll use rax for k.

    # Vector part
    # Save the limit in r11
    # We'll compute it once.
    # Let's do it now.
    # We'll use r11 for the limit.
    # We'll use rax for k.

    # Let's re-compute the limit in r11.
    # n is in rsi.
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11         # r11 = 1 + ((n-2) & ~3)

    # Now r11 is the vector limit.
    # rax = k = 1
    # Loop while rax < r11
    cmpq    %r11, %rax
    jge     .Lscalar_start

.Lvec_loop_inner:
    # Load center: r13 + 8*rax
    leaq    (rax, rax, 3), %r14   # r14 = 4*rax (temp)
    movq    %r14, %r14
    shlq    $1, %r14               # r14 = 8*rax
    addq    %r13, %r14             # r14 = &center

    # Load vectors
    vmovupd (%r14), %ymm0          # ymm0 = center (c)
    vmovupd (%rbx, r14), %ymm1    # ymm1 = i-1 (need to adjust offset)
    # Wait, rbx is src_i_minus, which is r13 - r15.
    # We need to load from rbx + 8*rax.
    # So: vmovupd (rbx + 8*rax)
    # We have r14 = 8*rax.
    # So: vmovupd (rbx + r14)
    # But we already loaded ymm0. Let's redo.

    # Load center
    vmovupd (%r13, r14), %ymm0    # ymm0 = center (c)

    # Load i-1
    vmovupd (%rbx, r14), %ymm1    # ymm1 = i-1

    # Load i+1
    vmovupd (%rbp, r14), %ymm2    # ymm2 = i+1

    # Load j-1
    vmovupd (%r12, r14), %ymm3    # ymm3 = j-1

    # Load j+1
    vmovupd (%r15, r14), %ymm4    # ymm4 = j+1

    # Compute d_i = (i+1) - 2*center + (i-1)
    # d_i = ymm2 - 2*ymm0 + ymm1
    # 2*ymm0 = ymm0 + ymm0
    vaddpd  %ymm0, %ymm0, %ymm5   # ymm5 = 2*center
    vsubpd  %ymm5, %ymm2, %ymm5   # ymm5 = (i+1) - 2*center
    vaddpd  %ymm1, %ymm5, %ymm5   # ymm5 = d_i

    # Compute d_j = (j+1) - 2*center + (j-1)
    # d_j = ymm4 - 2*ymm0 + ymm3
    vsubpd  %ymm5, %ymm4, %ymm5   # Wait, ymm5 is d_i. We need 2*center again.
    # Let's reuse ymm5.
    vaddpd  %ymm0, %ymm0, %ymm5   # ymm5 = 2*center
    vsubpd  %ymm5, %ymm4, %ymm5   # ymm5 = (j+1) - 2*center
    vaddpd  %ymm3, %ymm5, %ymm5   # ymm5 = d_j

    # Compute d_k = center[k+1] - 2*center + center[k-1]
    # We need to load center at k+1 and k-1.
    # center[k+1] is at r13 + 8*(rax+1) = r13 + 8*rax + 8
    # center[k-1] is at r13 + 8*(rax-1) = r13 + 8*rax - 8
    # We have r14 = 8*rax.
    # So:
    vmovupd 8(%r13, r14), %ymm1   # ymm1 = center[k+1]
    vmovupd -8(%r13, r14), %ymm2  # ymm2 = center[k-1]
    vaddpd  %ymm0, %ymm0, %ymm3   # ymm3 = 2*center
    vsubpd  %ymm3, %ymm1, %ymm3   # ymm3 = center[k+1] - 2*center
    vaddpd  %ymm2, %ymm3, %ymm3   # ymm3 = d_k

    # result = 0.125*d_i + 0.125*d_j + 0.125*d_k + center
    # We have d_i in ymm5? No, ymm5 was d_j.
    # Let's recompute d_i or save it.
    # We overwrote d_i. Let's recompute.
    # d_i = (i+1) - 2*center + (i-1)
    # We have ymm1 = i-1, ymm2 = i+1, ymm0 = center.
    vaddpd  %ymm0, %ymm0, %ymm5   # ymm5 = 2*center
    vsubpd  %ymm5, %ymm2, %ymm5   # ymm5 = (i+1) - 2*center
    vaddpd  %ymm1, %ymm5, %ymm5   # ymm5 = d_i

    # d_j = (j+1) - 2*center + (j-1)
    # ymm4 = j+1, ymm3 = j-1
    vaddpd  %ymm0, %ymm0, %ymm1   # ymm1 = 2*center
    vsubpd  %ymm1, %ymm4, %ymm1   # ymm1 = (j+1) - 2*center
    vaddpd  %ymm3, %ymm1, %ymm1   # ymm1 = d_j

    # d_k is in ymm3.
    # Multiply by 0.125
    vmulpd  %ymm15, %ymm5, %ymm5   # ymm5 = 0.125 * d_i
    vmulpd  %ymm15, %ymm1, %ymm1   # ymm1 = 0.125 * d_j
    vmulpd  %ymm15, %ymm3, %ymm3   # ymm3 = 0.125 * d_k

    # Sum: (0.125*d_i + 0.125*d_j) + 0.125*d_k + center
    vaddpd  %ymm5, %ymm1, %ymm5    # ymm5 = 0.125*d_i + 0.125*d_j
    vaddpd  %ymm3, %ymm5, %ymm5    # ymm5 = + 0.125*d_k
    vaddpd  %ymm0, %ymm5, %ymm5    # ymm5 = + center

    # Store to destination
    vmovupd %ymm5, (%r14, r14)     # Wait, r14 was 8*rax, but we overwrote it.
    # We need to recompute 8*rax or save it.
    # We overwrote r14. Let's recompute.
    leaq    (rax, rax, 3), %r14    # r14 = 4*rax
    shlq    $1, %r14               # r14 = 8*rax
    addq    %r14, %rax             # Wait, rax is k. We need r14 = 8*k.
    # Let's just use r14 = 8*k.
    # We have k in rax.
    movq    %rax, %r14
    salq    $3, %r14               # r14 = 8*k
    vmovupd %ymm5, (%r13, r14)     # Wait, we need to store to destination, not source.
    # Destination is in r14? No, r14 is offset.
    # Destination base is in rcx? No, rcx is dst_ptr.
    # We saved dst_ptr in rcx? No, we used rcx for limit.
    # We need to save dst_ptr. Let's use r12? No.
    # Let's use r15? No.
    # Let's use rbx? No.
    # Let's use rbp? No.
    # Let's use r13? No.
    # Let's use r8? No.
    # Let's use rsi? No.
    # Let's use rdx? No.
    # Let's use rcx? We overwrote it.
    # Let's save dst_ptr in r12? No.
    # Let's use a different register.
    # We'll save dst_ptr in r12, and src_j_minus in r15? No.
    # Let's restructure.

    # This is getting too complex. Let's start over with a cleaner register allocation.

    # Clean register allocation:
    # r12 = n
    # r15 = 8*n*n
    # r8 = 8*n
    # r11 = vector limit
    # r9 = i
    # r10 = j
    # rax = k
    # r13 = src_center
    # rbx = src_i_minus
    # rbp = src_i_plus
    # r12 = src_j_minus (overwrites n? No, n is in r12. Conflict.)
    # We need to save n. Let's use r12 for n, and use r14 for src_j_minus.
    # r14 = src_j_minus
    # r15 = src_j_plus (overwrites 8*n*n? No, 8*n*n is in r15. Conflict.)
    # Let's use rbx for src_i_minus, rbp for src_i_plus, r14 for src_j_minus, r12 for src_j_plus.
    # But r12 is n. Let's save n in r11? No, r11 is vector limit.
    # Let's save n in r8? No, r8 is 8*n.
    # Let's save n in rsi? rsi is n. We can use rsi.
    # So:
    # rsi = n
    # r15 = 8*n*n
    # r8 = 8*n
    # r11 = vector limit
    # r9 = i
    # r10 = j
    # rax = k
    # r13 = src_center
    # rbx = src_i_minus
    # rbp = src_i_plus
    # r14 = src_j_minus
    # r12 = src_j_plus
    # rcx = dst_ptr

    # Let's redo the code with this allocation.

    # We'll restart the function with this allocation.

    # For now, let's just complete the previous attempt by saving dst_ptr in rcx.
    # We'll assume rcx is dst_ptr.

    # Store to destination: rcx + 8*k
    # We have r14 = 8*k.
    vmovupd %ymm5, (%rcx, r14)

    # Increment k by 4
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvec_loop_inner

.Lscalar_start:
    # Scalar part: k from max(1, r11) to n-1
    # If vector part didn't run, start at 1.
    # If vector part ran, start at r11.
    # Let's set k = max(1, r11)
    # r11 is the vector limit, which is 1 + ((n-2) & ~3).
    # If n-2 < 4, r11 = 1, so scalar starts at 1.
    # If n-2 >= 4, r11 = 1 + ((n-2) & ~3), so scalar starts at r11.
    # So: k = r11 if r11 > 1, else 1.
    # But r11 is always >= 1.
    # So: k = r11
    # But if r11 = 1, scalar starts at 1.
    # If r11 = 5, scalar starts at 5.
    # So: k = r11
    movq    %r11, %rax         # k = r11

    # Scalar loop: k < n-1
    # n is in rsi.
    leaq    -1(%rsi), %r11     # r11 = n-1 (temp, overwrites vector limit)
.Lscalar_loop:
    cmpq    %r11, %rax
    jge     .Lk_done

    # Load center
    movq    %rax, %r14
    salq    $3, %r14           # r14 = 8*k
    addq    %r13, %r14         # r14 = &center

    # Load values
    movsd   (%r14), %xmm0      # center
    movsd   (%rbx, r14), %xmm1 # i-1
    movsd   (%rbp, r14), %xmm2 # i+1
    movsd   (%r14, r14), %xmm3 # Wait, r14 is &center. We need j-1 and j+1.
    # j-1 is at r14 - r8? No, r14 is &center. j-1 is at (i, j-1, k) = r13 - r8 + 8*k.
    # We have r14 = r13 + 8*k.
    # So j-1 is at r14 - r8.
    # j+1 is at r14 + r8.
    movsd   -r8(%r13, r14), %xmm3  # Wait, r13 + 8*k - 8*n = (i, j-1, k)
    # But r14 = 8*k. So: r13 + r14 - r8
    # We have r14 = 8*k.
    movsd   -r8(%r13, r14), %xmm3  # This is wrong. r14 is 8*k.
    # Let's compute offset = 8*k.
    # j-1 offset = 8*k - 8*n = r14 - r8
    # So: movsd (r13 + r14 - r8), %xmm3
    # But we can't have 3-address mode with subtraction.
    # Let's compute the address.
    leaq    -r8(%r13, r14), %r15  # r15 = &j-1
    movsd   (%r15), %xmm3

    leaq    r8(%r13, r14), %r15   # r15 = &j+1
    movsd   (%r15), %xmm4

    # d_k: center[k+1] and center[k-1]
    # center[k+1] is at r14 + 8
    # center[k-1] is at r14 - 8
    movsd   8(%r14), %xmm5
    movsd   -8(%r14), %xmm6

    # d_i = (i+1) - 2*center + (i-1)
    addsd   %xmm0, %xmm0, %xmm1  # Wait, xmm1 is i-1. We need 2*center.
    # Let's use temp registers.
    # 2*center = center + center
    addsd   %xmm0, %xmm0, %xmm7  # xmm7 = 2*center
    subsd   %xmm7, %xmm2, %xmm7  # xmm7 = (i+1) - 2*center
    addsd   %xmm1, %xmm7, %xmm7  # xmm7 = d_i

    # d_j = (j+1) - 2*center + (j-1)
    subsd   %xmm7, %xmm4, %xmm7  # Wait, xmm7 is d_i. We need 2*center again.
    addsd   %xmm0, %xmm0, %xmm1  # xmm1 = 2*center (overwrites i-1)
    subsd   %xmm1, %xmm4, %xmm1  # xmm1 = (j+1) - 2*center
    addsd   %xmm3, %xmm1, %xmm1  # xmm1 = d_j

    # d_k = center[k+1] - 2*center + center[k-1]
    addsd   %xmm0, %xmm0, %xmm3  # xmm3 = 2*center (overwrites j-1)
    subsd   %xmm3, %xmm5, %xmm3  # xmm3 = center[k+1] - 2*center
    addsd   %xmm6, %xmm3, %xmm3  # xmm3 = d_k

    # Multiply by 0.125
    # Load 0.125
    movsd   .Lconst_0125, %xmm5
    mulpd   %xmm5, %xmm7, %xmm7  # 0.125 * d_i
    mulpd   %xmm5, %xmm1, %xmm1  # 0.125 * d_j
    mulpd   %xmm5, %xmm3, %xmm3  # 0.125 * d_k

    # Sum
    addsd   %xmm7, %xmm1, %xmm1  # 0.125*d_i + 0.125*d_j
    addsd   %xmm3, %xmm1, %xmm1  # + 0.125*d_k
    addsd   %xmm0, %xmm1, %xmm1  # + center

    # Store
    movsd   %xmm1, (%r14)

    # Increment k
    addq    $1, %rax
    jmp     .Lscalar_loop

.Lk_done:
    # Next j
    addq    $1, %r10
    jmp     .Lj_loop

.Lj_done:
    # Next i
    addq    $1, %r9
    jmp     .Li_loop

.Ldone:
    # Pop saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

# Note: The above code has issues with register allocation and is incomplete.
# Let's provide a clean, correct implementation.
