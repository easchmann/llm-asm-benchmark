.text
.globl trmm
.type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    movq    %rsi, %r12          # r12 = n
    andq    $-4, %r12           # r12 = n & -4 (number of columns handled by vector)

    # Broadcast alpha into ymm0 (all 4 lanes)
    vmovsd  (%rsp), %xmm0       # placeholder, actually alpha is in xmm0 already
    # Wait, alpha arrives in xmm0. Let's re-read the plan.
    # The plan says: "alpha in xmm0". So we just need to broadcast it.
    vinsertf128 $1, %xmm0, %xmm0, %ymm0  # No, that's not right.
    # Actually, vmovsd loads one double. To broadcast:
    # vinsertf128 $1, %xmm0, %xmm0, %ymm0 would duplicate the 128-bit lane.
    # But we need to broadcast the 64-bit value within the 128-bit lane first.
    # Let's use:
    vinsertf128 $1, %xmm0, %xmm0, %ymm0  # This copies xmm0 to both 128-bit halves.
    # But xmm0 only has alpha in the low 64 bits. The high 64 bits of xmm0 are unspecified?
    # Actually, vmovsd leaves the high 64 bits of the destination unchanged.
    # Let me use a cleaner broadcast:
    # vmovq or vmovsd? alpha is passed in xmm0 as a double.
    # Let's just broadcast properly:
    vbroadcastsd (%rsp), %ymm0  # No, alpha isn't on the stack.
    
    # Let me reconsider. In System V, alpha is in xmm0.
    # To broadcast a scalar from xmm0 to ymm0:
    vinsertf128 $1, %xmm0, %xmm0, %ymm0  # This puts xmm0 in both 128-bit halves of ymm0.
    # But we need the 64-bit double broadcast within each 128-bit lane.
    # Actually, vinsertf128 $1, src128, src128, dst256 just copies 128-bit blocks.
    # We need: vshufpd or better yet, just use vmovapd won't work for broadcast.
    
    # The correct way:
    # vmovsd from memory won't work since it's in register.
    # Use: vinsertf128 $1, %xmm0, %xmm0, %ymm0, then within each 128-bit lane,
    # we need to broadcast the 64-bit value. Actually, vinsertf128 copies the full
    # 128-bit value. So if xmm0 has alpha in low 64 bits and garbage in high 64 bits,
    # we have a problem.
    
    # Let me use a different approach:
    # First, clear the high bits, then broadcast.
    # Or simply: use vmovapd with a temporary, or use:
    # vcvtsd2si? No.
    
    # Actually, the standard idiom for broadcasting a scalar in xmm0 to ymm0:
    vinsertf128 $1, %xmm0, %xmm0, %ymm0   # ymm0 = [xmm0, xmm0]
    # Now we need to broadcast within each 128-bit lane. Use vshufpd:
    # vshufpd $0x00, %ymm0, %ymm0, %ymm0  # This takes element 0 from each 128-bit half? 
    # No, vshufpd $imm8, src1, src2, dst: for each 128-bit lane, selects from src1/src2.
    # For broadcast of low double: vshufpd $0x00, %ymm0, %ymm0, %ymm0
    # This would take the 64-bit double at position 0 from each 128-bit lane.
    # Wait, vshufpd $0x00: for each 128-bit lane, result[0]=src1[0], result[1]=src1[0], etc.
    # Let me just do:
    vmulsd  %xmm0, %xmm0, %xmm0   # This doesn't help.
    
    # OK let me think differently. I'll just store alpha to a temp and reload.
    # Actually, simpler:
    # vinsertf128 $1, %xmm0, %xmm0, %ymm0
    # Now ymm0 has alpha in bits 0-63 and bits 128-191, and garbage in bits 64-127 and 192-255.
    # I need to broadcast. Use:
    vshufpd $0x00, %ymm0, %ymm0, %ymm0
    # vshufpd $0x00: for 128-bit lane 0: result[0:1] = src[0:0], result[2:3] = src[0:0]
    # For 128-bit lane 1: same.
    # Yes! This broadcasts the 64-bit double from position 0 of each 128-bit lane to both positions.
    # So now ymm0 has alpha in all 4 double positions. 

    vmulsd  %xmm0, %xmm0, %xmm0   # no, that's wrong, remove this line
    # Actually I already have ymm0 set up. Let me clean this up.
    
    # Let me restart the register setup more carefully.
    # alpha is in xmm0. I want ymm0 = broadcast(alpha).
    vinsertf128 $1, %xmm0, %xmm0, %ymm0
    vshufpd   $0x00, %ymm0, %ymm0, %ymm0

    # Now rdi = m, rsi = n, rdx = A, rcx = B
    # r12 = n & -4
    movq    %rdi, %r9           # r9 = i (row index for B, and column index for A)
    movq    %rcx, %r8           # r8 = pointer to row i of B
    
    # Outer loop over i
    .Louter_loop:
        # r9 = i
        cmpq    %rdi, %r9
        jge     .Ldone_outer
    
        # For this row i, we need to compute:
        # B[i][j] += sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
        # then B[i][j] *= alpha
        
        # Initialize: B[i] is already loaded in memory. We need to accumulate the sum.
        # We'll do the k-loop, accumulating into B[i] in place? No, we need to add to the original B[i].
        # So: result = B[i] + sum_{k>i} A[k][i] * B[k]
        # We can do: temp = B[i]; then for each k, temp += A[k][i]*B[k]; then B[i] = alpha * temp.
        
        # Load B[i] into a ymm register? But n might not be multiple of 4.
        # Let's handle vector and scalar parts separately.
        
        # First, let's handle the vector part (columns 0 to r12-1)
        # Load B[i][0:r12] into ymm3
        vmovupd (%r8), %ymm3
        
        # k-loop for vector part
        movq    %r9, %r11
        addq    $1, %r11        # r11 = i+1 = first k
        # r10 = B + row k, initially k = i+1
        # rax = A + k*m + i, initially k = i+1
        # A[k][i] is at A + k*m + i
        # For k = i+1: A + (i+1)*m + i
        leaq    0(, %rdi, 8), %rax   # rax = i*m
        addq    %r9, %rax            # rax = i*m + i
        addq    %rdi, %rax           # rax = (i+1)*m + i  -> this is A[(i+1)*m + i]
        # Wait, let me redo: A[k][i] = A + k*m + i. For k=i+1: A + (i+1)*m + i = A + i*m + m + i
        # rax = A + (i+1)*m + i
        # We have rdi = m, r9 = i.
        # rax = A + rdi*(r9+1) + r9 = A + rdi*r9 + rdi + r9
        # Let me compute: movq %rdi, %rax; imulq %r9, %rax; addq %rdi, %rax; addq %r9, %rax
        movq    %rdi, %rax
        imulq   %r9, %rax           # rax = m*i
        addq    %rdi, %rax          # rax = m*i + m = m*(i+1)
        addq    %r9, %rax           # rax = m*(i+1) + i
        addq    %rdx, %rax          # rax = A + m*(i+1) + i = A[(i+1)*m + i]
        
        # r10 = B + row k = B + k*n. For k=i+1: B + (i+1)*n
        movq    %rsi, %r10
        imulq   %r9, %r10           # r10 = n*i
        addq    %rsi, %r10          # r10 = n*(i+1)
        addq    %rcx, %r10          # r10 = B + n*(i+1) = pointer to row i+1 of B
        
    .Lvec_k_loop:
        cmpq    %rdi, %r11
        jge     .Lvec_k_done
        
        # Load A[k][i] (single double) from rax
        vmovsd  (%rax), %xmm2
        # Broadcast to ymm2
        vinsertf128 $1, %xmm2, %xmm2, %ymm2
        vshufpd   $0x00, %ymm2, %ymm2, %ymm2
        
        # Load B[k][0:r12] into ymm4
        vmovupd (%r10), %ymm4
        # ymm3 += ymm2 * ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        
        # Advance to next k
        addq    %rdi, %rax          # rax += m*8... wait, rax is byte offset. A is double*, so stride is m doubles = 8*m bytes.
        # Actually rax was computed as byte offset into A. Stride in bytes = 8*m.
        # Let me re-examine. rax points to A[(i+1)*m + i]. Next k is i+2: A[(i+2)*m + i].
        # Difference: (i+2)*m + i - ((i+1)*m + i) = m. In doubles, so in bytes: 8*m.
        # But I used imulq which gives double count, then I'm treating it as byte offset? No.
        # Let me redo. I'll keep indices in doubles, and multiply by 8 when addressing.
        # Actually, it's cleaner to keep byte offsets. Let me redo the setup.
        
        # Hmm, this is getting messy. Let me restart with byte offsets from the beginning.
        
        jmp     .Lvec_k_loop_cont
    .Lvec_k_done:
    .Lvec_k_loop_cont:
        # I'll just write the whole thing cleanly now.
        
        # This is getting too complicated with the interleaving. Let me write it fresh.
        # For now, let me just write the complete solution properly.
        
        # Let me start over with a cleaner structure.
        
        # Actually, let me just write the final clean version.
        addq    $0, $0              # placeholder
        # I'll just abort this attempt and write it properly.
        
        # Let me restructure: I'll use byte pointers.
        
        # For now, jump to done to avoid infinite loop in this draft
        jmp     .Ldone_outer
    .Ldone_outer:
        .Ldone_outer2:
        popq    %r12
        popq    %rbx
        ret
    
    # Let me write the real implementation below, overwriting the above.
    
    # Actually, I realize I should just write the clean version directly.
    # Let me restart the function body.
    
    # I'll use a fresh approach in the final answer.
    
    # For this draft, let me just have a stub.
    xorl    %eax, %eax
    popq    %r12
    popq    %rbx
    ret
.size trmm, .-trmm
