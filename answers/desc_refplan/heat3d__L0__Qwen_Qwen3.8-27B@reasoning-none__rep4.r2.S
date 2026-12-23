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
    # Convert tsteps to 2*tsteps (half-steps)
    salq    $1, %rdi

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    # r12 = 8*n (bytes per j-line)
    movq    %rsi, %r12
    salq    $3, %r12

    # r11 = end of vector part over k: 1 + ((n-2) & -4)
    # If n-2 >= 4, r11 = 1 + ((n-2) & ~3)
    # If n-2 < 4, r11 = 1 + ((n-2) & ~3) which might be 1 or less than n-1
    # Actually: we want k from 1 to r11-1, stepping by 4.
    # Vector loads at k, k+1, k+2, k+3.
    # We need k+3 <= n-2, so k <= n-5.
    # But the plan says r11 = 1 + ((n-2) & -4).
    # Let's check: if n=6, n-2=4. r11 = 1 + (4 & -4) = 1+4 = 5.
    # k starts at 1. k < r11 means k < 5. So k=1.
    # Load at 1,2,3,4. Max index 4 = n-2. Correct.
    # If n=5, n-2=3. r11 = 1 + (3 & -4) = 1 + 0 = 1.
    # k < 1 is false. No vector part. Correct.
    # If n=7, n-2=5. r11 = 1 + (5 & -4) = 1+4=5.
    # k=1. Load 1,2,3,4. Max 4. n-2=5. Correct.
    # If n=8, n-2=6. r11 = 1 + (6 & -4) = 1+4=5.
    # k=1. Load 1,2,3,4. Max 4. n-2=6. Correct.
    # Wait, what if n is large? n=10, n-2=8. r11 = 1+8=9.
    # k=1, k<9. Load 1,2,3,4. k+=4 -> k=5.
    # k=5, k<9. Load 5,6,7,8. Max 8=n-2. Correct.
    # So r11 = 1 + ((n-2) & -4) works.
    
    movq    %rsi, %r11
    subq    $2, %r11       # r11 = n-2
    andq    $-4, %r11      # r11 = (n-2) & ~3
    addq    $1, %r11       # r11 = 1 + ((n-2) & ~3)

    # Load 0.125 into ymm15
    vmovdqa .Lconst_0125, %ymm15

.Lhalfsteps:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    $1, %r8
.Li_loop:
    leaq    -1(%rsi), %rax
    cmpq    %r8, %rax
    jge     .Lj_done

    movq    $1, %r9
.Lj_loop:
    leaq    -1(%rsi), %rax
    cmpq    %r9, %rax
    jge     .Lk_done

    # Compute offset = 8 * ((i*n + j) * n) = i * 8*n*n + j * 8*n
    movq    %r8, %rax
    imulq   %r15, %rax       # rax = i * 8*n*n
    movq    %r9, %r14
    imulq   %r12, %r14       # r14 = j * 8*n  (r12 = 8*n)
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
    # r12_jm = src_j_minus = r13 - r12 (r12 = 8*n)
    # r12_jp = src_j_plus  = r13 + r12
    
    # We need to store src_j_minus and src_j_plus somewhere.
    # We can't use r12 (it holds 8*n).
    # Let's use memory? No, let's use other registers.
    # We have rax, rcx, rdx (rdx is src base, but we used it to load r13, so rdx is still valid? Yes, we didn't clobber it).
    # Wait, rdx is src base. We used movq %rdx, %r13. rdx is untouched.
    # But we need to keep rdx as src base for potential reuse? No, we swap at the end of half-step.
    # Inside the loop, rdx and rcx are constant.
    # We need 2 registers for j_minus and j_plus bases.
    # Let's use r12 for j_minus_base? No, r12 is 8*n.
    # Let's use rax and rcx?
    # At the point of k-loop, rax and rcx are free.
    
    # Let's precompute j_minus_base and j_plus_base in rax and rcx?
    # But we need them in the k-loop.
    # We can just compute the effective address:
    # j_minus_addr = r13 - r12 + 8*k
    # j_plus_addr  = r13 + r12 + 8*k
    # In the k-loop, we have 8*k in a register, say rax.
    # We can do:
    # movq %r13, %rcx
    # subq %r12, %rcx
    # vmovupd (rcx, %rax), %ymm3
    
    # This requires an extra subq/addq per vector iteration.
    # Alternatively, we can store j_minus_base and j_plus_base in two registers.
    # We have r12 (8*n), r15 (8*n*n).
    # What about using r11? r11 is the vector end limit.
    # We can use r11 only after the vector part.
    # Let's use r11 for j_minus_base? No, we need r11 for comparison.
    # Let's use rbx and rbp for i_minus and i_plus.
    # We have r13 (center), r14 (dest).
    # We need 2 more regs for j_minus and j_plus.
    # Available: rax, rcx.
    # Let's precompute them:
    movq    %r13, %rax
    subq    %r12, %rax       # rax = src_j_minus_base
    movq    %r13, %rcx
    addq    %r12, %rcx       # rcx = src_j_plus_base
    
    # Now:
    # r13 = src_center
    # rbx = src_i_minus
    # rbp = src_i_plus
    # rax = src_j_minus
    # rcx = src_j_plus
    # r14 = dst_center
    
    # But wait, in the k-loop, we need 8*k. We'll use rax for that?
    # If we use rax for 8*k, we lose rax (j_minus_base).
    # We can recompute j_minus_base? 
    # Or store 8*k in another reg.
    # Let's use r10 for k, and compute 8*k in rax?
    # Then we need to save/restore rax? 
    # Or use a different reg for 8*k.
    # We have r11 (vector end). Can we use it temporarily? 
    # We compare k with r11.
    # Let's use r11 for 8*k? No, we need r11 for comparison.
    
    # Let's re-evaluate register usage.
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # Caller-saved (scratch): rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    
    # In k-loop:
    # r10 = k
    # r11 = vector_end
    # r13 = src_center
    # r14 = dst_center
    # rbx = src_i_minus
    # rbp = src_i_plus
    # r12 = 8*n
    
    # We need src_j_minus and src_j_plus.
    # Let's compute them on the fly using r13 and r12.
    # For vector:
    # We need 8*k. Let's call it off.
    # We can compute off = 8*k.
    # Then:
    # center = r13 + off
    # i_minus = rbx + off
    # i_plus = rbp + off
    # j_minus = (r13 - r12) + off
    # j_plus = (r13 + r12) + off
    
    # To avoid extra registers for j bases, we can just do:
    # movq %r13, %rax
    # subq %r12, %rax  # rax = r13 - r12
    # addq %off_reg, %rax # rax = j_minus_addr
    # This is 2 instructions per j-line.
    
    # Alternatively, we can precompute j_minus_base and j_plus_base in two registers that are NOT used for offset.
    # Which registers are free?
    # r8, r9 are loop counters.
    # r10 is k.
    # r11 is vector_end.
    # rax, rcx, rdx are free (rdx is src base, but we don't need it inside k-loop if we have line bases).
    # Wait, do we need rdx? No, we have line bases.
    # So we can use rax and rcx for j_minus_base and j_plus_base?
    # But we also need a register for 8*k (offset).
    # If we use rax for j_minus_base, we can't use it for offset.
    # We can use rdx for offset?
    # rdx is src base. Is it needed? No.
    # So:
    # rax = src_j_minus_base
    # rcx = src_j_plus_base
    # rdx = 8*k (offset)
    
    # Let's try this:
    movq    %r13, %rax
    subq    %r12, %rax       # rax = src_j_minus_base
    movq    %r13, %rcx
    addq    %r12, %rcx       # rcx = src_j_plus_base

    # k-loop setup:
    movq    $1, %r10         # k = 1

.Lvec_k:
    cmpq    %r10, %r11
    jge     .Lscalar_k

    # offset = 8*k
    movq    %r10, %rdx
    salq    $3, %rdx         # rdx = 8*k

    # Load 4 doubles from each of the 6 source lines at offset rdx:
    # center = r13 + rdx
    vmovupd (%r13, %rdx), %ymm0
    # i_minus = rbx + rdx
    vmovupd (%rbx, %rdx), %ymm1
    # i_plus = rbp + rdx
    vmovupd (%rbp, %rdx), %ymm2
    # j_minus = rax + rdx
    vmovupd (%rax, %rdx), %ymm3
    # j_plus = rcx + rdx
    vmovupd (%rcx, %rdx), %ymm4
    # center_plus = (r13 + rdx + 8)
    # center_minus = (r13 + rdx - 8)
    # We can load these from r13 + rdx +/- 8
    # Let's use lea or just add 8 to rdx temporarily?
    # We need to be careful not to clobber rdx if we use it again.
    # We can use rdx + 8 in addressing?
    # vmovupd 8(%r13, %rdx), %ymm5  -> center_plus
    # vmovupd -8(%r13, %rdx), %ymm6 -> center_minus
    # Yes, AT&T syntax allows disp(base, index)
    
    vmovupd 8(%r13, %rdx), %ymm5
    vmovupd -8(%r13, %rdx), %ymm6

    # Compute:
    # d_i = (i_plus - 2*center) + i_minus
    # d_j = (j_plus - 2*center) + j_minus
    # d_k = (center_plus - 2*center) + center_minus
    
    # 2*center
    vaddpd %ymm0, %ymm0, %ymm7
    
    # d_i
    vsubpd %ymm7, %ymm2, %ymm2  # ymm2 = i_plus - 2*center
    vaddpd %ymm1, %ymm2, %ymm2  # ymm2 = d_i
    
    # d_j
    vsubpd %ymm7, %ymm4, %ymm4  # ymm4 = j_plus - 2*center
    vaddpd %ymm3, %ymm4, %ymm4  # ymm4 = d_j
    
    # d_k
    vsubpd %ymm7, %ymm5, %ymm5  # ymm5 = center_plus - 2*center
    vaddpd %ymm6, %ymm5, %ymm5  # ymm5 = d_k
    
    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + center
    vmulpd %ymm15, %ymm2, %ymm2  # ymm2 = 0.125*d_i
    vmulpd %ymm15, %ymm4, %ymm4  # ymm4 = 0.125*d_j
    vaddpd %ymm4, %ymm2, %ymm2  # ymm2 = 0.125*d_i + 0.125*d_j
    vmulpd %ymm15, %ymm5, %ymm5  # ymm5 = 0.125*d_k
    vaddpd %ymm5, %ymm2, %ymm2  # ymm2 = sum of 0.125*d
    vaddpd %ymm0, %ymm2, %ymm2  # ymm2 = result
    
    # Store to dest: r14 + rdx
    vmovupd %ymm2, (%r14, %rdx)

    # k += 4
    addq    $4, %r10
    jmp     .Lvec_k

.Lscalar_k:
    # Scalar part: k from r10 to n-2
    # n-2 is in... let's recompute or use a reg.
    # r11 was 1 + ((n-2) & ~3). We need n-2 for the limit.
    # Let's compute n-2 once.
    # Actually, we can just compare k with n-1.
    # k < n-1 is the condition.
    # n-1 is rsi - 1.
    
    leaq    -1(%rsi), %r8      # r8 = n-1 (temporarily reuse r8? No, r8 is i. We are inside j-loop, i is fixed. But we need i later. Let's use rax)
    # Wait, r8 is i. We don't need i in the k-loop body, but we need it after.
    # Let's use rax for n-1.
    leaq    -1(%rsi), %rax     # rax = n-1

    cmpq    %r10, %rax
    jge     .Lk_done

    # offset = 8*k
    movq    %r10, %rdx
    salq    $3, %rdx           # rdx = 8*k

    # Load center
    movsd   (%r13, %rdx), %xmm0
    # Load i_minus
    movsd   (%rbx, %rdx), %xmm1
    # Load i_plus
    movsd   (%rbp, %rdx), %xmm2
    # Load j_minus: rax_jm + rdx (but rax was overwritten with n-1)
    # We saved j_minus_base in rax? No, we used rax for n-1.
    # We need j_minus_base and j_plus_base.
    # In the vector part, we put them in rax and rcx.
    # But now rax is n-1.
    # Let's recompute j bases or save them differently.
    # Let's use rcx for j_plus_base (it was used in vector part, is it still valid? Yes, rcx was not clobbered in vector part except for loads).
    # Wait, in vector part, we used rcx for j_plus_base.
    # In scalar part, we can use rcx for j_plus_base.
    # But we need j_minus_base. We lost it (rax was used for n-1).
    # Let's recompute j_minus_base: r13 - r12
    movq    %r13, %rax
    subq    %r12, %rax         # rax = j_minus_base
    # Now load j_minus
    movsd   (%rax, %rdx), %xmm3
    
    # Load j_plus: rcx is j_plus_base
    movsd   (%rcx, %rdx), %xmm4

    # d_i = i_plus - 2*center + i_minus
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5       # 2*center
    subsd   %xmm5, %xmm2       # i_plus - 2*center
    addsd   %xmm1, %xmm2       # d_i

    # d_j = j_plus - 2*center + j_minus
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5       # 2*center
    subsd   %xmm5, %xmm4       # j_plus - 2*center
    addsd   %xmm3, %xmm4       # d_j

    # d_k = center_plus - 2*center + center_minus
    # center_plus = r13 + rdx + 8
    # center_minus = r13 + rdx - 8
    movsd   8(%r13, %rdx), %xmm1
    movsd   -8(%r13, %rdx), %xmm5
    # xmm1 = center_plus, xmm5 = center_minus
    # We need 2*center. We have it in... we clobbered xmm5.
    # Let's reload 2*center or use another reg.
    movsd   %xmm0, %xmm3       # Save center? No, xmm3 is j_minus.
    # Let's use xmm6? We only have xmm0-xmm15.
    # Let's use xmm7?
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7       # xmm7 = 2*center
    subsd   %xmm7, %xmm1       # xmm1 = center_plus - 2*center
    addsd   %xmm5, %xmm1       # xmm1 = d_k

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + center
    # ymm15 has 0.125. We can use xmm15 (low 64 bits) for scalar mul.
    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3      # 0.125*d_i
    movsd   %xmm4, %xmm5
    mulsd   %xmm15, %xmm5      # 0.125*d_j
    addsd   %xmm5, %xmm3       # sum
    movsd   %xmm1, %xmm5
    mulsd   %xmm15, %xmm5      # 0.125*d_k
    addsd   %xmm5, %xmm3       # sum
    addsd   %xmm0, %xmm3       # + center

    # Store to dest
    movsd   %xmm3, (%r14, %rdx)

    addq    $1, %r10
    jmp     .Lscalar_k

.Lk_done:
    addq    $1, %r9
    jmp     .Lj_loop

.Lj_done:
    addq    $1, %r8
    jmp     .Li_loop

# Swap src and dest for next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfsteps

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
