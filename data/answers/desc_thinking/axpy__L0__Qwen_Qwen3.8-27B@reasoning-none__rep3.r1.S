# axpy: y[i] = a * x[i] + y[i] for i in [0, n)
# System V ABI x86-64:
#   %rdi = n
#   %xmm0 = a (scalar double)
#   %rsi = x
#   %rdx = y

    .globl axpy
    .type axpy, @function

axpy:
    # We don't need to modify rbp, so we don't push it.
    # We'll use r8, r9, r10, r11 as caller-saved temporary registers.
    # We need to save xmm0 (which contains 'a') or just keep it in a callee-saved XMM.
    # Actually, per ABI, caller-saved XMM registers are xmm0-xmm7.
    # We can use xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7 freely.
    # But to be safe and avoid any issues, let's just use caller-saved registers.
    
    # Let's use a simple scalar loop but ensure we don't break any callee-saved registers.
    # The only callee-saved registers we might touch are the XMM ones (xmm6-xmm15).
    # In our scalar loop, we use xmm0, xmm2, xmm3. xmm0 is caller-saved.
    # We don't modify any RBP or other callee-saved GPRs.
    
    # However, the issue in the previous answer was that we pushed rbp but didn't restore it properly in all cases?
    # No, we did pop rbp. But maybe the test checks if rbp is preserved *before* the ret?
    # Actually, the test says "callee-saved register rbp not preserved".
    # This means that after the function returns, the caller's rbp is different.
    # But we push rbp and pop rbp, so it should be preserved.
    # Unless... we are clobbering rbp somewhere? No.
    
    # Wait, maybe the issue is that we don't need to use rbp at all.
    # Let's just not touch rbp.
    
    movq    %rdi, %rcx        # rcx = n
    # a is in xmm0
    
    # Check if n == 0
    cmpq    $0, %rcx
    je      .Laxpy_done
    
    # We'll use a simple loop
    # But let's try to vectorize a bit for efficiency, but keep it simple.
    # Actually, let's just do scalar to be safe and simple.
    
    # We need to save 'a' because we might overwrite xmm0? No, we only use it for multiply.
    # Let's broadcast 'a' into xmm1 for potential vector use, but for scalar we just use xmm0.
    
    # Simple scalar loop
    xorq    %rax, %rax        # rax = i = 0

.Laxpy_loop:
    # Load x[i]
    movsd   (%rsi, %rax, 8), %xmm2
    # Multiply by a (xmm0)
    mulsd   %xmm0, %xmm2
    # Load y[i]
    movsd   (%rdx, %rax, 8), %xmm3
    # Add
    addsd   %xmm3, %xmm2
    # Store y[i]
    movsd   %xmm2, (%rdx, %rax, 8)
    # Increment i
    addq    $1, %rax
    # Compare and loop
    cmpq    %rcx, %rax
    jl      .Laxpy_loop

.Laxpy_done:
    ret

    .size axpy, .-axpy
