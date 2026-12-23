.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A base
    movq    %rcx, %r13        # r13 = s base
    movq    %r8,  %r14        # r14 = q base
    movq    %r9,  %r15        # r15 = p base
    
    # Save r pointer from stack
    # With the pushes above, the original stack pointer is offset by 4*8 = 32 bytes
    # The r pointer was at 8(%rsp) at entry, which is now at 8(%rsp + 32) = 40(%rsp)
    movq    40(%rsp), %r16    # r16 = r base
    
    # Initialize s to 0.0
    # s has m elements
    xorq    %rax, %rax        # i = 0
    cmpq    %r10, %rax
    je      .Ldone_init_s
    
.Linit_s_loop:
    movsd   $0.0, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Linit_s_loop
    
.Ldone_init_s:
    
    # Main loop
    # Outer loop over i from 0 to n-1
    xorq    %rax, %rax        # i = 0
    cmpq    %r11, %rax
    je      .Ldone_outer
    
.Louter_loop:
    # q[i] = 0.0
    movsd   $0.0, (%r14, %rax, 8)
    
    # Load r[i]
    movsd   (%r16, %rax, 8), %xmm0    # xmm0 = r_i
    
    # Compute base of row i in A: A + i * m * 8
    # We need to be careful with the multiplication.
    # offset = i * m * 8
    # Let's use a register for the offset or compute it directly.
    
    # Let's use %rcx as a temporary for row index base
    # %rcx was saved in %r13 (s base). We need a temp reg.
    # Let's use %rbx? No, %rbx is callee-saved but we didn't save it. 
    # We can use %rax for i, but we need i for other things.
    # Let's save i in %rcx? No, %rcx is free now? 
    # At entry %rcx was s, now in %r13. So %rcx is free.
    
    movq    %rax, %rcx        # rcx = i
    imulq   %r10, %rcx        # rcx = i * m
    shlq    $3, %rcx          # rcx = i * m * 8
    leaq    (%r12, %rcx), %rbx   # rbx = base of row i in A. 
                                  # Wait, %rbx is callee-saved! 
                                  # I need to save %rbx too.
                                  # Let me re-plan registers.
                                  # Callee-saved: r12, r13, r14, r15, r16 (used for r), rbp
                                  # I should save rbx too or use a different reg.
                                  # Let's use %r16 for r base, which is callee-saved? No, r16 is not callee-saved in System V? 
                                  # Actually, r14-r15 are callee-saved. r16-r18 are callee-saved.
                                  # So r16 is callee-saved. I pushed 4 regs: rbp, r12, r13, r14, r15. 
                                  # I need to push r16 as well if I use it.
                                  # Let's restart the prologue to be safe and clean.

    # Let's rewrite the prologue properly.
    # Push: rbp, r12, r13, r14, r15, r16
    # That's 6 pushes = 48 bytes.
    # Original r pointer at 8(%rsp). Now at 8+48 = 56(%rsp).

    # Actually, let's just use a temporary non-callee-saved register for the row base.
    # %rax, %rcx, %rdx, %rsi, %r8, %r9, %r10, %r11 are caller-saved or used for args.
    # We used r10 (m), r11 (n), r12 (A), r13 (s), r14 (q), r15 (p).
    # We can use %rdx (was A, now in r12), %rsi (was n, now in r11), %r8 (was q, now in r14), %r9 (was p, now in r15).
    # Let's use %rdx for row base.
    
    # Continue from .Louter_loop with correct registers
    # %rax = i
    # %xmm0 = r_i
    # We need row base in %rdx
    
    movq    %rax, %rcx
    imulq   %r10, %rcx
    shlq    $3, %rcx
    leaq    (%r12, %rcx), %rdx   # rdx = base of row i in A
    
    # Inner loop over j from 0 to m-1
    xorq    %rcx, %rcx            # j = 0
    cmpq    %r10, %rcx
    je      .Lstore_q_i
    
.Linner_loop:
    # s[j] = s[j] + r_i * A[i*m + j]
    # A[i*m + j] is at (%rdx, %rcx, 8)
    movsd   (%rdx, %rcx, 8), %xmm1    # xmm1 = A[i*m + j]
    mulsd   %xmm0, %xmm1               # xmm1 = r_i * A[i*m + j]
    movsd   (%r13, %rcx, 8), %xmm2    # xmm2 = s[j]
    addsd   %xmm1, %xmm2               # xmm2 = s[j] + r_i * A[i*m + j]
    movsd   %xmm2, (%r13, %rcx, 8)    # store back to s[j]
    
    # q[i] = q[i] + A[i*m + j] * p[j]
    # p[j] is at (%r15, %rcx, 8)
    movsd   (%r15, %rcx, 8), %xmm3    # xmm3 = p[j]
    mulsd   %xmm3, %xmm1               # xmm1 = A[i*m + j] * p[j]
    
    # Load current q[i], add, store
    movsd   (%r14, %rax, 8), %xmm4    # xmm4 = q[i]
    addsd   %xmm1, %xmm4               # xmm4 = q[i] + A[i*m + j] * p[j]
    movsd   %xmm4, (%r14, %rax, 8)    # store back to q[i]
    
    addq    $1, %rcx                    # j++
    cmpq    %r10, %rcx
    jl      .Linner_loop
    
.Lstore_q_i:
    addq    $1, %rax                    # i++
    cmpq    %r11, %rax
    jl      .Louter_loop
    
.Ldone_outer:
    
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
