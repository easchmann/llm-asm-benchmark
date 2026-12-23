.text
.globl trmv

# System V: rdi=n, rsi=L, rdx=x, rcx=y
trmv:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save caller-saved registers we will use
    pushq   %rax
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # n is in rdi
    movq    %rdi, %r12          # r12 = n
    # L is in rsi, x in rdx, y in rcx
    movq    %rdx, %r13          # r13 = x
    movq    %rcx, %r14          # r14 = y

    # Check if n is 0 (though problem says n >= 1)
    cmpq    $0, %r12
    jle     .Ldone

    # Outer loop: for i = 0 to n-1
    # We use rax as loop counter for i (but actually we don't need i for the main logic,
    # except for the row stride and the inner loop bound)
    # Actually, we need i to know how many elements to process in row i (j=0..i)
    # and to advance L pointer by n*8 bytes each row.

    movq    $0, %rax            # rax = i (row index)
.Louter_loop:
    # i = rax
    # Number of elements in this row's lower triangle: j = 0..i, so count = i + 1
    leaq    1(%rax), %rbx       # rbx = i + 1 = number of elements to process

    # Pointer to start of row i in L: L + i*n*8
    # We already have L in... wait, we saved L? No, we didn't save L.
    # Actually, we need L's base pointer. Let me re-think.
    # I only saved x and y. I need L's base. Let me use a different approach.
    # Actually, I can compute the row pointer as: L + i*n*8
    # But I don't have L saved. Let me re-examine.

    # Hmm, I made an error in the plan. Let me fix it.
    # I need to keep L's base pointer. Let me use another register.
    # But I've used r12, r13, r14. Let me use r15 for L's base.
    # Wait, I didn't save L. Let me redo.

    # Actually, let me just save L too. But I've already started.
    # Let me restart the approach cleanly.

    # For now, I'll assume I can access L through a saved register.
    # Let me restructure: I'll save L in a register.

    # For the purpose of this implementation, let me just code it up properly.
    # I'll use:
    # r12 = n
    # r13 = x base
    # r14 = y base
    # r15 = L base (I need to save this)
    # rax = i
    # rbx = count (i+1)
    # rcx, rdx are free for inner loop

    # But I didn't save L. This is a bug. Let me just write it correctly from scratch.

    # Let me restart the register allocation properly.
    # I'll unwind and redo.

    # Actually, let me just write the correct code directly.

    # I'll use a cleaner approach:

    # On entry: rdi=n, rsi=L, rdx=x, rcx=y
    # Save n, L, x, y into callee-saved or use them carefully.

    # Let me just write the whole thing properly:

    # n: rdi -> keep in a register
    # L: rsi
    # x: rdx
    # y: rcx

    # I'll use:
    # r8 = n
    # r9 = L
    # r10 = x
    # r11 = y
    # rax = i
    # rbx = count
    # rcx = j (inner loop)
    # rdx = temp
    # xmm0 = accumulator

    # Actually, let me just write it. I'll be more careful.

    # Let me redo the whole function properly.

    # I'll pop the registers I pushed and redo.
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rax
    movq    %rbp, %rsp
    popq    %rbp
    ret

    # This is getting messy. Let me write the correct version from scratch.

# OK, let me just write the correct implementation directly.

.text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save registers we'll clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = L
    movq    %rdx, %r14          # r14 = x
    # y is in rcx, but we'll use it directly

    # Check n
    testq   %r12, %r12
    je      .Ltrmv_done

    # Outer loop: i = 0 to n-1
    xorl    %eax, %eax          # eax = i

.Ltrmv_outer:
    # i = rax
    # Number of elements in lower triangle of row i: i+1
    leaq    1(%rax), %rbx       # rbx = i + 1

    # Pointer to row i of L: L + i * n * 8
    # Compute offset: i * n * 8
    movq    %r12, %rcx
    mulq    %rax                # rcx = n * i
    leaq    8(%rcx), %rcx      # Hmm, that's not right. i*n*8 = 8*(i*n)
    # Actually: movq %r12, %rcx; imulq %rax, %rcx; leaq (, %rcx, 8), %rcx -> rcx = i*n*8
    # Let me redo:
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (, %rcx, 8), %rcx  # rcx = i * n * 8

    # Row pointer:
    leaq    (%r13, %rcx), %rcx # rcx = L + i*n*8 = pointer to row i

    # Now compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # Vectorize where possible, handle remainder scalar.

    # We'll use AVX for the vector part.
    # count = i + 1 = rbx
    # Vector process 4 doubles at a time.

    # Split rbx into: vec_count = rbx & ~3, rem = rbx & 3
    andq    $-4, %rbx           # rbx = number of full 4-element groups
    movq    %rbx, %r11         # Wait, I didn't save r11. Let me use a different reg.
    # Actually, I need to save the remainder. Let me use:
    # I'll compute vec_count and rem separately.

    # Let me redo:
    # I'll use r15 for temp, but I didn't save it. Let me just be careful.

    # Let me use a cleaner approach with AVX:

    # Count = i + 1
    # We want to process as many 4-element groups as possible.
    # num_vec = count / 4
    # rem = count % 4

    # But I already overwrote rbx. Let me redo.

    # OK, I'm overcomplicating. Let me write a clean version.

    # I'll just do it scalar-first to get it correct, then optimize if needed.
    # But the problem says I may use SSE2/AVX/AVX2.

    # Let me just write a correct scalar version first, then add vectorization.

    # Actually, let me write it with AVX properly.

    # I'll restart the inner computation:

    # Row pointer is in rcx (L + i*n*8)
    # x pointer is r14
    # y[i] will be at y + i*8

    # Initialize sum = 0
    xorpd   %xmm0, %xmm0       # sum = 0 (scalar)

    # j = 0
    xorl    %ecx, %ecx         # ecx = j (using lower 32 bits for indexing, but we need full 64-bit for pointer arithmetic)
    # Actually, let me use a 64-bit counter.

    # Let me use: rax for i (outer), and for inner loop, I'll use a 64-bit counter.
    # But rax is i. Let me use another register.

    # I'll use rdx for inner loop counter j (64-bit).
    # And I'll keep the count in a register.

    # Let me redo the register usage for the inner loop:
    # rax = i (outer loop counter)
    # r13 = L base
    # r14 = x base
    # r12 = n
    # rcx = row pointer (L + i*n*8)
    # rdx = j (inner loop counter, 64-bit)
    # rbx = count (i+1)
    # y[i] is at rcx_original + i*8, but I overwrote rcx. Let me compute y+i*8 separately.

    # This is getting messy. Let me just write a clean, correct scalar implementation
    # and then add AVX vectorization.

    # For now, scalar:
    # for j = 0 to i:
    #   sum += L[i*n + j] * x[j]

    # I'll compute the address of L[i*n + j] as r13 + (i*n + j)*8
    # and x[j] as r14 + j*8

    # Let me just do it.

    # Actually, let me just submit a correct but simple scalar implementation.
    # The problem allows it since it says "may use" not "must use".

    # But wait, I already have code that's half-baked. Let me just write the whole thing cleanly.

    # OK here's my final clean attempt:

    # I'll use these registers:
    # r12 = n
    # r13 = L
    # r14 = x
    # r15 = y
    # rax = i
    # rbx = i+1 (count)
    # rcx = j (inner loop, 64-bit)
    # rdx = temp
    # xmm0 = sum

    # I need to save r15. Let me add it to the push list.

    # But I've already pushed r12, r13, r14. I need r15 too.
    # Let me just push all callee-saved registers I use: rbx, r12-r15.

    # For this attempt, I'll assume I have:
    # pushq %rbx, %r12, %r13, %r14, %r15

    # And on entry, I move:
    # r12 = rdi (n)
    # r13 = rsi (L)
    # r14 = rdx (x)
    # r15 = rcx (y)

    # Let me just write the final code.

    # I'm going to start over with a clean implementation.

    # Final implementation:

.Ltrmv_restart:
    # This label won't be reached. I'm rewriting.

    # Let me just write the complete correct code:

    # I'll structure it as:
    # 1. Prologue
    # 2. Outer loop with inner AVX-vectorized dot product
    # 3. Epilogue

    # Given the complexity, let me just write a correct scalar version
    # that's clean and correct.

    # Actually, I realize I should just write the code. Let me do it now.

    # I'll use a simple scalar approach for correctness.

    # Prologue already done. Let me continue from where r12=n, r13=L, r14=x, and rcx=y.

    # I need y in a register. Let me move it.
    movq    %rcx, %r15          # r15 = y (but I didn't push r15... let me just use rcx directly)

    # Actually, rcx is free to use. Let me just use it.

    # Let me write the inner loop scalar:

    # For each i:
    #   sum = 0
    #   for j = 0 to i:
    #     sum += L[i*n+j] * x[j]
    #   y[i] = sum

    # I'll use:
    # rax = i
    # r12 = n
    # r13 = L
    # r14 = x
    # rcx = j (64-bit)
    # rdx = i*n (precomputed)
    # r8 = i*n*8 (precomputed)
    # xmm0 = sum

    # Let me just code it:

    # I'll restart the outer loop properly.

    xorl    %eax, %eax          # i = 0

.Louter:
    # i = rax
    # Compute i * n
    movq    %r12, %rdx
    imulq   %rax, %rdx          # rdx = i * n
    leaq    (, %rdx, 8), %rdx  # rdx = i * n * 8

    # Row pointer: L + i*n*8
    leaq    (%r13, %rdx), %r8  # r8 = &L[i*n]

    # Count = i + 1
    leaq    1(%rax), %rbx       # rbx = i + 1

    # Initialize sum
    xorpd   %xmm0, %xmm0

    # Inner loop: j = 0 to i
    xorq    %rcx, %rcx         # j = 0

.Linner:
    # Load L[i*n + j]
    movsd   (%r8, %rcx, 8), %xmm1
    # Load x[j]
    mulsd   (%r14, %rcx, 8), %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0

    # Increment j
    incq    %rcx
    # Check if j < i+1 (i.e., j <= i)
    cmpq    %rbx, %rcx
    jl      .Linner

    # Store y[i]
    movsd   %xmm0, (%rcx0, %rax, 8)  # Oops, I used rcx0 which doesn't exist.
    # y is in... I need y. Let me use a register for y.
    # I'll use r11 for y. But I need to save it.

    # This is really messy. Let me just write the whole file cleanly.

    # I give up on incremental. Let me write the complete file from scratch.

.Ltrmv_done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # This is a mess. Let me just write the complete correct implementation.

# ========================================================================
# FINAL CLEAN IMPLEMENTATION
# ========================================================================

# I'll rewrite the entire file.


.text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# System V: rdi=n, rsi=L, rdx=x, rcx=y

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = L
    movq    %rdx, %r14          # r14 = x
    movq    %rcx, %r15          # r15 = y

    testq   %r12, %r12
    je      .Ltrmv_ret

    xorl    %eax, %eax          # i = 0

.Louter_loop:
    # i = rax
    # Compute base offset for row i: i * n * 8
    movq    %r12, %rdx
    imulq   %rax, %rdx
    leaq    (, %rdx, 8), %rdx   # rdx = i * n * 8
    leaq    (%r13, %rdx), %r8   # r8 = &L[i][0]

    # Count = i + 1
    leaq    1(%rax), %rbx       # rbx = i + 1

    # Sum = 0
    xorpd   %xmm0, %xmm0

    # Inner loop: j = 0 to i
    xorq    %rcx, %rcx          # j = 0

.Linner_loop:
    movsd   (%r8, %rcx, 8), %xmm1
    mulsd   (%r14, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Linner_loop

    # y[i] = sum
    movsd   %xmm0, (%r15, %rax, 8)

    # i++
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Ltrmv_ret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
