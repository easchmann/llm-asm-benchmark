	.text
	.globl sort8
	.type sort8, @function

sort8:
    # System V calling convention:
    # rdi = n
    # rsi = a
    # We need to save callee-saved registers we use: rbp, r12-r15, and red zone considerations
    # Actually, let's save rbp and any other callee-saved regs we use.
    # We'll use r12-r15 for some things, rbp as frame pointer (optional)
    
    # Save rbp (though we don't strictly need a frame, it's good practice)
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers we will use: r12, r13, r14, r15
    # Actually, let's think about which registers we need.
    
    # We'll iterate over blocks of 8. For each block, we do 19 compare-exchange operations.
    # We can unroll the 19 operations.
    
    # Let's use:
    # rdi = original n (but we'll modify it, so save it)
    # rsi = original a (but we'll modify it, so save it)
    # 
    # Let's save rdi and rsi to callee-saved regs since we'll be modifying them.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = a (base pointer to array)
    
    # Loop over blocks of 8 elements
    # r14 = current offset in elements (0, 8, 16, ...)
    # We compute base = a + r14*8
    
    xorq    %r14, %r14    # r14 = offset in elements = 0
    xorq    %rbx, %rbx     # rbx = 0 (maybe for something)
    
.block_loop:
    # base address = r13 + r14 * 8
    leaq    8(%r14), %rax   # this is wrong, we need r13 + r14*8
    # Actually: leaq 0(%r13, %r14, 8), %rax  -- no, that's not right either
    # We want: addr = r13 + r14 * 8
    # But r14 is in elements, and each element is 8 bytes.
    # Actually, the C code does: v = a + g where g is in elements (a + g means a + g*8 bytes)
    # So offset in bytes = g * 8
    # r14 = g (in elements)
    # byte offset = r14 * 8
    
    # Let's just use r14 as the byte offset directly, incrementing by 64 each iteration.
    # Actually, let me restructure: r14 = current element index (0, 8, 16, ...)
    # base = r13 + r14 * 8
    
    movq    %r13, %rax
    leaq    (%rax, %r14, 8), %rax   # rax = base address of the 8-element block
    
    # Now perform the 19 compare-exchanges on v[0..7]
    # v[0] is at rax+0, v[1] at rax+8, v[2] at rax+16, ..., v[7] at rax+56
    
    # {0, 1}
    movq    (%rax), %rcx        # v[0]
    movq    8(%rax), %rdx       # v[1]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, (%rax)
    movq    %rcx, 8(%rax)
1:
    # {2, 3}
    movq    16(%rax), %rcx      # v[2]
    movq    24(%rax), %rdx      # v[3]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 16(%rax)
    movq    %rcx, 24(%rax)
1:
    # {4, 5}
    movq    32(%rax), %rcx      # v[4]
    movq    40(%rax), %rdx      # v[5]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 32(%rax)
    movq    %rcx, 40(%rax)
1:
    # {6, 7}
    movq    48(%rax), %rcx      # v[6]
    movq    56(%rax), %rdx      # v[7]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 48(%rax)
    movq    %rcx, 56(%rax)
1:
    # {0, 2}
    movq    (%rax), %rcx        # v[0]
    movq    16(%rax), %rdx      # v[2]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, (%rax)
    movq    %rcx, 16(%rax)
1:
    # {1, 3}
    movq    8(%rax), %rcx       # v[1]
    movq    24(%rax), %rdx      # v[3]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 8(%rax)
    movq    %rcx, 24(%rax)
1:
    # {4, 6}
    movq    32(%rax), %rcx      # v[4]
    movq    48(%rax), %rdx      # v[6]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 32(%rax)
    movq    %rcx, 48(%rax)
1:
    # {5, 7}
    movq    40(%rax), %rcx      # v[5]
    movq    56(%rax), %rdx      # v[7]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 40(%rax)
    movq    %rcx, 56(%rax)
1:
    # {1, 2}
    movq    8(%rax), %rcx       # v[1]
    movq    16(%rax), %rdx      # v[2]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 8(%rax)
    movq    %rcx, 16(%rax)
1:
    # {5, 6}
    movq    40(%rax), %rcx      # v[5]
    movq    48(%rax), %rdx      # v[6]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 40(%rax)
    movq    %rcx, 48(%rax)
1:
    # {0, 4}
    movq    (%rax), %rcx        # v[0]
    movq    32(%rax), %rdx      # v[4]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, (%rax)
    movq    %rcx, 32(%rax)
1:
    # {3, 7}
    movq    24(%rax), %rcx      # v[3]
    movq    56(%rax), %rdx      # v[7]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 24(%rax)
    movq    %rcx, 56(%rax)
1:
    # {1, 5}
    movq    8(%rax), %rcx       # v[1]
    movq    40(%rax), %rdx      # v[5]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 8(%rax)
    movq    %rcx, 40(%rax)
1:
    # {2, 6}
    movq    16(%rax), %rcx      # v[2]
    movq    48(%rax), %rdx      # v[6]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 16(%rax)
    movq    %rcx, 48(%rax)
1:
    # {1, 4}
    movq    8(%rax), %rcx       # v[1]
    movq    32(%rax), %rdx      # v[4]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 8(%rax)
    movq    %rcx, 32(%rax)
1:
    # {3, 6}
    movq    24(%rax), %rcx      # v[3]
    movq    48(%rax), %rdx      # v[6]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 24(%rax)
    movq    %rcx, 48(%rax)
1:
    # {2, 4}
    movq    16(%rax), %rcx      # v[2]
    movq    32(%rax), %rdx      # v[4]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 16(%rax)
    movq    %rcx, 32(%rax)
1:
    # {3, 5}
    movq    24(%rax), %rcx      # v[3]
    movq    40(%rax), %rdx      # v[5]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 24(%rax)
    movq    %rcx, 40(%rax)
1:
    # {3, 4}
    movq    24(%rax), %rcx      # v[3]
    movq    32(%rax), %rdx      # v[4]
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rdx, 24(%rax)
    movq    %rcx, 32(%rax)
1:
    
    # Next block: r14 += 8
    addq    $8, %r14
    cmpq    %r12, %r14
    jl      .block_loop
    
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size sort8, .-sort8
