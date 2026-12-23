    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V calling convention:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (const double *)
    #   %rdx = y (double *)
    #   %r8, %r9 are caller-saved, and so are %rax, %rcx, %rdi, %rsi, %rdx, %rbx, %rsp, %rbp, %r12-%r15 (callee-saved)
    #
    # We need to preserve: %rbx, %rbp, %r12-%r15, %r8, %r9? No, r8/r9 are caller-saved.
    # Actually, we only need to save callee-saved registers if we use them.
    # Let's use: %rbx (n), %r12 (x ptr), %r13 (y ptr), %r14 (end pointer or count), %xmm0 (a - keep it)
    #
    # Strategy:
    # - Save callee-saved registers we use: %rbx, %rbp, %r12, %r13, %r14
    # - Use %rbx for n (or keep it in %rdi and save %rdi? No, %rdi is caller-saved)
    # - Let's save: %rbx, %rbp, %r12, %r13, %r14
    # - %rbx = n
    # - %r12 = x
    # - %r13 = y
    # - %xmm0 = a (preserved throughout)
    
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %rbx    # n
    movq %rsi, %r12    # x
    movq %rdx, %r13    # y
    # %xmm0 already has a
    
    testq %rbx, %rbx
    jle .Laxpy_done
    
    # We'll do a vectorized loop using YMM (AVX) if possible, or XMM.
    # Since we can use AVX/AVX2, let's use 256-bit operations (8 doubles per iteration).
    # But we need to be careful about alignment. Let's just do it without alignment checks
    # for simplicity, or handle unaligned loads (AVX supports unaligned).
    # Actually, let's do a simple loop with 8-element blocks using VYMM.
    # For the remainder, use scalar or smaller vector.
    
    # Let's compute how many full 8-element blocks we can process.
    # But n is a long (64-bit). 8 elements per iteration.
    # n / 8 for the vector loop, n % 8 for the remainder.
    
    # Alternatively, just do a while loop checking remaining count.
    # Let's use:
    #   %r14 = n (remaining)
    #   %r12 = x pointer
    #   %r13 = y pointer
    #   %xmm0 = a (we'll load it into %xmm1, %xmm2 for vector ops? Actually we need a in multiple YMM regs)
    
    # Load a into a YMM register: vbroadcastsd or just vmovsd to xmm then vinsertf128, or use vbroadcastsd
    # Let's use: vmovsd %xmm0, %xmm1; then vinsertf128 to get a YMM with a in all 8 lanes? 
    # Actually, for FMA: vfmadd231pd, we need the scalar a in each lane.
    # Easier: vbroadcastsd %xmm0, %ymm1  (a in all 8 lanes)
    
    vbroadcastsd %xmm0, %ymm1  # ymm1 = a replicated in all 8 lanes
    
    # Loop: process 8 elements at a time while n >= 8
    # But we need to handle the general case. Let's do:
    #   while n > 0:
    #       if n >= 8: process 8
    #       else: process n (scalar or small vector)
    #       n -= processed
    
    # Let's use a cleaner approach:
    #   Compute full_blocks = n / 8, remainder = n % 8
    #   Process full_blocks with 8-element vector ops
    #   Process remainder with scalar
    
    # Actually, let's just do a loop with n remaining:
    #   cmp $8, %rbx
    #   jae .Lvec_loop
    #   # scalar path
    #   ...
    #   jmp .Laxpy_done
    
    # For the vector loop, we need to be careful. Let me restructure:
    
    # Save %rbx as n. We'll use %rbx as the count.
    # In the vector part, decrement by 8.
    
    # Let's check if n >= 8
    cmpq $8, %rbx
    jb .Laxpy_scalar_entry  # if n < 8, go to scalar
    
    .Lvec_loop:
    # Process 8 elements
    # x is at %r12, y is at %r13
    # Load 8 doubles from x
    vmovupd %ymm0, (%r12)   # ymm0 = x[0..7]
    vmovupd %ymm2, (%r13)   # ymm2 = y[0..7]
    # ymm1 has a
    # Compute y = a*x + y using FMA
    vfmadd231pd %ymm0, %ymm1, %ymm2  # ymm2 = a*ymm0 + ymm2 = a*x + y
    vmovupd %ymm2, (%r13)   # store back
    addq $64, %r12          # 8 * 8 bytes
    addq $64, %r13
    subq $8, %rbx
    cmpq $8, %rbx
    jae .Lvec_loop
    
    # Now handle the remainder (0 to 7 elements)
    # If rbx is 0, we're done
    testq %rbx, %rbx
    jz .Laxpy_done
    
.Laxpy_scalar_entry:
    # Process remaining elements scalarly
    # We still have %r12 = x, %r13 = y, %rbx = count (0 to 7)
    # %xmm0 = a
    .Lscalar_loop:
    # Load x[i]
    movsd (%r12), %xmm3
    # Load y[i]
    movsd (%r13), %xmm4
    # y[i] = a * x[i] + y[i]
    # Use: mulsd a, then addsd
    mulsd %xmm0, %xmm3   # xmm3 = a * x[i]
    addsd %xmm4, %xmm3   # xmm3 = a*x[i] + y[i]
    movsd %xmm3, (%r13)
    addq $8, %r12
    addq $8, %r13
    decq %rbx
    testq %rbx, %rbx
    jnz .Lscalar_loop
    
.Laxpy_done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    
    .size axpy, .-axpy
