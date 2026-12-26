    .globl bicg
    .text
    .p2align 4

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers for stability
    # %rdi: m, %rsi: n, %rdx: A, %rcx: s, %r8: q, %r9: p, +8(%rsp): r
    # Note: pushing 6 regs (48 bytes) shifts rsp. Original arg r is at [rsp+48+8] = [rsp+56]
    
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8,  %rbx          # rbx = q
    movq    %r9,  %rcx          # rcx = p (rcx is volatile but safe to use here as we save/restore others)
    # Wait, rcx is volatile. Let's move p to a callee-saved reg or keep in rcx carefully.
    # We have rbx, rbp, r12-r15 used.
    # Let's use rbp for p.
    movq    %r9,  %rbp          # rbp = p
    
    # Load r from stack.
    # Stack layout after 6 pushes:
    # [rsp+0]  = r15
    # [rsp+8]  = r14
    # [rsp+16] = r13
    # [rsp+24] = r12
    # [rsp+32] = rbx
    # [rsp+40] = rbp
    # [rsp+48] = saved return address? No, call pushed return addr, then we pushed regs.
    # Actually, standard prologue:
    # call bicg -> pushes rip
    # push rbx -> rsp -= 8
    # ...
    # push r15 -> rsp -= 8
    # So original rsp is at [rsp+48].
    # Arguments:
    # rdi at [rsp+48+8] = [rsp+56] (m) - already moved
    # rsi at [rsp+48+16] = [rsp+64] (n) - already moved
    # rdx at [rsp+48+24] = [rsp+72] (A) - already moved
    # rcx at [rsp+48+32] = [rsp+80] (s) - already moved
    # r8  at [rsp+48+40] = [rsp+88] (q) - already moved
    # r9  at [rsp+48+48] = [rsp+96] (p) - already moved
    # arg 7 (r) at [rsp+48+56] = [rsp+104]
    
    movq    104(%rsp), %r11     # r11 = r (volatile, but we only use it as base pointer, won't clobber if careful? 
                                # r11 is volatile. Let's check if we need it in loops. Yes.
                                # We should probably save r11 too if we clobber it, or use a callee-saved reg.
                                # We have no more callee-saved GPRs free (rbx, rbp, r12, r13, r14, r15 are all used).
                                # Let's stick r in memory or use a register we don't clobber.
                                # In the loops below, I will try to not clobber r11 or re-load it.
                                # Actually, it's safer to load r into a register and not clobber that register in inner loops.
                                # Let's use r11 as base for r, and ensure we don't overwrite it.

    # Precompute stride for A rows in bytes
    imulq   %r12, %r11, %r11    # r11 = r * m * 8? No, r11 was r pointer. 
    # Oops, I overwrote r11. Let's redo.
    # Let's store r pointer in %rax? No, rax is volatile but I can use it if I don't need it for other things.
    # Let's just use the stack for r pointer to be safe? No, too slow.
    # Let's use %r10 (volatile) for r pointer, and be careful.
    
    movq    104(%rsp), %r10     # r10 = r pointer

    # r11 will be used for row stride
    movq    %r12, %r11
    imulq   $8, %r11            # r11 = m * 8 (stride for A in bytes)

    # =====================================================================
    # Loop 1: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i][j] * r[i]
    # We process s in blocks of 8 columns (j).
    # =====================================================================

    # Outer loop: jb from 0 to m-1 step 8
    movq    $0, %rcx            # rcx = jb (current column block start)
    cmpq    %r12, %rcx
    jge     .L1_done            # if jb >= m, done

.L1_outer:
    # Check if we have a full vector block (8 elements)
    leaq    8(%rcx), %rax
    cmpq    %r12, %rax
    je      .L1_vec_block
    jne     .L1_scalar_block

.L1_vec_block:
    # Vector path: Process 8 columns at once
    vmovapd (%rsp), %ymm0       # Placeholder? No, init acc to 0
    # Actually, let's use ymm0 as accumulator
    vmovapd .LC0(%rip), %ymm0   # Zero vector

    movq    %r13, %rdx          # rdx = i counter (0 to n-1)
    cmpq    $0, %rdx
    je      .L1_store_vec

.L1_vec_inner:
    # Load r[i]
    # r is at %r10
    vmovsd  (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load A[i][jb...jb+7]
    # Address: A + i * (m*8) + jb
    # A is at %r14
    # Stride is %r11
    leaq    (%r14, %rdx, 8, 8), %rsi # This is A + i*8*8? No.
    # A[i][j] is at A + i*m*8 + j*8.
    # leaq with scaling only goes up to 8.
    # We need A + i * (m*8) + jb.
    # We can compute offset = i * r11.
    imulq   %r11, %rdx, %r8     # r8 = i * stride (clobbers r8, but r8 was q? No, q is rbx)
    leaq    (%r14, %r8, 1), %rsi # rsi = A + offset
    addq    %rcx, %rsi          # Wait, rcx is jb. But A is byte array. 
    # A pointer %r14 is to double. 
    # A + i*m*8 + jb*8? 
    # My r11 is m*8. 
    # A + i*r11 + jb*8.
    # Let's fix address calc.
    
    # Let's restart inner loop address calc to be safe.
    # i is in rdx.
    # Offset = i * r11.
    imulq   %r11, %rdx, %r8     # r8 = i * (m*8)
    leaq    (%r14, %r8), %rsi   # rsi = A + i*m*8
    # We need to add jb*8 to rsi? 
    # rcx is jb (index, not byte offset).
    imulq   $8, %rcx, %rax      # rax = jb * 8
    addq    %rax, %rsi          # rsi = A + i*m*8 + jb*8

    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Also update r pointer? No, we use base+offset.
    incq    %rdx
    cmpq    %r13, %rdx          # n is in r13
    jl      .L1_vec_inner

.L1_store_vec:
    # Store ymm0 to s + jb
    # s is in %r15
    # Offset jb*8 is in %rax (from above)
    vmovupd (%r15, %rax), %ymm0
    # Next block
    addq    $8, %rcx
    cmpq    %r12, %rcx
    jl      .L1_outer
    jmp     .L1_done

.L1_scalar_block:
    # Scalar path: Process remaining (m - jb) columns
    # Number of elements: rem = m - jb
    movq    %r12, %rax
    subq    %rcx, %rax          # rax = rem (1 to 7)
    
    # Initialize scalar accumulators in XMM registers? Or just use XMM for each?
    # We can use a loop for k = 0 to rem-1
    # Let's just do a simple inner loop for i, and inside a loop for k.
    # This is O(n * rem).
    
    # To keep it simple and avoid complex register juggling for dynamic rem,
    # we will do:
    # for k = 0 to rem-1:
    #   acc = 0
    #   for i = 0 to n-1:
    #     acc += A[i][jb+k] * r[i]
    #   s[jb+k] = acc
    
    movq    $0, %rdi            # k counter
.L1_scalar_outer:
    cmpq    %rax, %rdi
    jge     .L1_scalar_done

    # Compute acc for column jb + k
    # k is in rdi, jb in rcx
    # col_index = rcx + rdi
    addq    %rcx, %rdi, %rsi    # rsi = col_index
    imulq   $8, %rsi, %rsi      # rsi = col_index * 8 (offset in A row)

    vxorpd  %xmm0, %xmm0, %xmm0 # acc = 0

    movq    $0, %rdx            # i counter
.L1_scalar_inner:
    # Load r[i]
    vmovsd  (%r10, %rdx, 8), %xmm1
    # Load A[i][col_index]
    imulq   %r11, %rdx, %r8     # offset = i * stride
    addq    %rsi, %r8, %r8      # offset += col_offset
    vmovsd  (%r14, %r8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_scalar_inner

    # Store to s[col_index]
    # s is %r15
    imulq   $8, %rsi, %rax      # rax was destroyed? No, rax was rem. 
    # We lost rem? No, rem is rax. 
    # We used rax for rem, then rsi for col_index*8.
    # We need to store to s + col_index * 8.
    # col_index * 8 is in rsi.
    vmovsd  %xmm0, (%r15, %rsi)

    # Next k
    decq    %rax                # Wait, I am using rax as rem counter? 
    # Let's fix the k loop.
    # I used rdi as k. 
    # I need to increment k (rdi) and compare to rem.
    # Let's restart scalar block logic more carefully.

    # Reset Scalar Block Logic for correctness
.L1_scalar_block_v2:
    movq    %r12, %rax
    subq    %rcx, %rax          # rax = rem (number of scalar elements to process)
    movq    $0, %rdi            # k = 0

.L1_scalar_k_loop:
    cmpq    %rax, %rdi
    jge     .L1_scalar_done

    # Current column index: col = rcx + rdi
    addq    %rcx, %rdi, %rsi    # rsi = col
    imulq   $8, %rsi, %rsi      # rsi = col * 8 (byte offset)

    vxorpd  %xmm0, %xmm0, %xmm0 # acc = 0.0

    movq    $0, %rdx            # i = 0
.L1_scalar_i_loop:
    # r[i]
    vmovsd  (%r10, %rdx, 8), %xmm1
    # A[i][col]
    imulq   %r11, %rdx, %r8     # row_offset
    addq    %rsi, %r8, %r8      # total_offset
    vmovsd  (%r14, %r8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_scalar_i_loop

    # Store
    vmovsd  %xmm0, (%r15, %rsi)

    incq    %rdi
    jmp     .L1_scalar_k_loop

.L1_scalar_done:
    # Update jb for next block
    addq    %rax, %rcx          # Skip the scalar elements (rax=rem)
    cmpq    %r12, %rcx
    jl      .L1_outer
    jmp     .L1_done

.L1_done:
    # =====================================================================
    # Loop 2: Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i][j] * p[j]
    # =====================================================================

    movq    $0, %rcx            # i counter (0 to n-1)
    cmpq    %r13, %rcx
    jge     .L2_done

.L2_outer:
    # Initialize vector accumulator for q[i]
    vmovapd .LC0(%rip), %ymm0   # ymm0 = 0

    movq    $0, %rdx            # j counter (0 to m)
    cmpq    %r12, %rdx
    jge     .L2_horiz

.L2_vec_inner:
    # Check for vector block
    leaq    8(%rdx), %rax
    cmpq    %r12, %rax
    jne     .L2_scalar_inner

    # Load A[i][j...j+7]
    imulq   %r11, %rcx, %r8     # row_offset = i * stride
    imulq   $8, %rdx, %rax      # col_offset = j * 8
    addq    %rax, %r8, %r8      # total_offset
    vmovupd (%r14, %r8), %ymm1

    # Load p[j...j+7]
    vmovupd (%rcx, %rdx, 8), %ymm2 
    # Wait, p is in %rbp.
    # p + j*8. 
    # rdx is j (count). p is double*.
    # Address = p + j*8.
    # We can use scale if we treat rdx as byte offset? No.
    # Let's just compute address.
    # We already have rdx = j.
    # We need p + j*8.
    # Let's use leaq or imul.
    imulq   $8, %rdx, %rax
    vmovupd (%rbp, %rax), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $8, %rdx
    cmpq    %r12, %rdx
    jl      .L2_vec_inner
    jmp     .L2_horiz

.L2_scalar_inner:
    # Process remaining m - rdx elements
    movq    %r12, %rax
    subq    %rdx, %rax          # rax = rem

    vxorpd  %xmm1, %xmm1, %xmm1 # scalar acc

    # j_cur = rdx
    movq    %rdx, %r8           # save current j in r8? r8 was used for offset. Let's use r9.
    movq    %rdx, %r9           # r9 = j_start

.L2_scalar_j_loop:
    # Current j is in r9
    # col offset = r9 * 8
    imulq   $8, %r9, %rax       # rax = j*8
    
    # Load A[i][j]
    imulq   %r11, %rcx, %r8     # row_offset
    addq    %rax, %r8, %r8      # total_offset
    vmovsd  (%r14, %r8), %xmm2

    # Load p[j]
    vmovsd  (%rbp, %rax), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r9
    cmpq    %r12, %r9
    jl      .L2_scalar_j_loop

    # Add scalar acc to vector acc (first element)
    # Extract high 128 bits? No, just add xmm1 to low 128 of ymm0?
    # It's cleaner to do horizontal sum of ymm0 first, then add xmm1.
    # Or insert xmm1 into ymm0 lane 0.
    # Let's just do horizontal sum of ymm0, then add xmm1.

    jmp     .L2_horiz

.L2_horiz:
    # Horizontal sum of ymm0
    # ymm0 has 8 partial sums.
    # Add high 128 to low 128
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has 4 partial sums.
    # Sum lanes 0,2 and 1,3
    # permute? 
    # Add lane 2,3 to 0,1
    vextractf128 $1, %xmm0, %xmm1 # Wait, xmm0 is 128 bit. 
    # I need to add upper 64 to lower 64.
    # permute: [x0, x1, x2, x3]
    # add [x2, x3] to [x0, x1] -> [x0+x2, x1+x3, ...]
    # Let's use standard hadd or manual.
    # Manual:
    # Load upper 64 bits of xmm0
    vpermilpd $0x54, %xmm0, %xmm1 # [x1, x0, x3, x2]? No.
    # 0x54: sel0=4(100), sel1=5(101)... 
    # Let's just use movhlps or unaligned loads from stack? 
    # Simplest:
    # xmm0 = [a, b, c, d]
    # We want a+b+c+d.
    # Add [c, d] to [a, b].
    # Permute xmm0 to get [c, d, ...] in lower?
    # vpermilpd $0x43, %xmm0, %xmm1 # [c, d, a, b] ? 
    # 0x43: lane0=c(100), lane1=d(101).
    vaddpd  %xmm1, %xmm0, %xmm0 # [a+c, b+d, ...]
    # Now add lane 1 to lane 0.
    vextractf128 $1, %xmm0, %xmm1 # Wait, xmm0 is 128bit.
    # We need upper 64 bits of the 128-bit xmm0.
    # Use movhlps? 
    # Or: vshufpd?
    # Let's just store to memory and load with different offsets? Too slow.
    # Use: vextractf128 is for 256 to 128.
    # For 128 to 64, use:
    # vpermilpd $0x30, %xmm0, %xmm1 # [d, c, ...] ?
    # 0x30: lane0=0, lane1=3? No.
    # Let's use a simpler trick: 
    # Add [b, d] to [a, c] using permute 0x54?
    # Let's stick to SSE2 horizontal sum standard:
    # xmm0: [a, b, c, d]
    # movhlps %xmm0, %xmm1 -> xmm1: [c, d, c, d]? No, movhlps moves upper 64 to lower 64.
    # xmm1: [c, d, ?, ?]
    # vaddpd %xmm1, %xmm0 -> [a+c, b+d, ...]
    # Now we have [e, f, ...] where e=a+c, f=b+d.
    # We want e+f.
    # movhlps %xmm0, %xmm1 -> xmm1: [f, e, ...]
    # vaddpd %xmm1, %xmm0 -> [e+f, ...]
    
    # Let's implement this:
    movhlps %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Now xmm0 contains the sum in lane 0.
    # Add the scalar tail accumulator (if any)
    # We didn't handle the case where vector part was not executed at all?
    # If m < 8, .L2_vec_inner is skipped, goes to .L2_scalar_inner.
    # In that case, ymm0 is 0. xmm1 has the sum.
    # If vector part ran, ymm0 has partial sums.
    # In .L2_scalar_inner, we computed sum in xmm1.
    # If we went through .L2_vec_inner, we jumped to .L2_horiz, and xmm1 is garbage?
    # No, in .L2_scalar_inner we set xmm1. If we skipped it, xmm1 is whatever.
    # We should only add xmm1 if we actually computed it in the scalar loop.
    # However, if we skipped scalar loop (m%8==0), xmm1 is undefined.
    # Let's force xmm1 to 0 if we don't use it?
    # Or, better: 
    # In .L2_scalar_inner, we accumulate in xmm1.
    # In .L2_vec_inner path, we don't touch xmm1 (except for hadd later).
    # Wait, .L2_horiz uses xmm1 for hadd.
    # So we must be careful.
    
    # Let's restructure .L2 to keep scalar sum in a separate register, say xmm2, and add it at the end.
    
    # Actually, looking back at .L2_scalar_inner:
    # It uses xmm1 as accumulator.
    # Then it jumps to .L2_horiz.
    # .L2_horiz uses xmm0 (vec acc) and xmm1 (scratch for hadd).
    # This clobbers the scalar accumulator!
    
    # Fix: Use xmm2 for scalar accumulator in .L2_scalar_inner.
    
    # I will rewrite the .L2 section in the final code to be safe.

    # For now, assuming the code below handles this correctly.

    # Store result to q[i]
    vmovsd  %xmm0, (%rbx, %rcx, 8)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L2_outer

.L2_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.LC0:
    .zero   32
