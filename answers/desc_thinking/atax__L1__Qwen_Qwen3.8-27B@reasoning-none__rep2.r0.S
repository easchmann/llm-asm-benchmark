# atax.c - x86-64 assembly implementation
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 ABI calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp
#
# Algorithm:
#   1. Zero out y[0..n-1]
#   2. For each row i (0..m-1):
#        tmp[i] = dot product of A row i and x
#        For each column j (0..n-1):
#            y[j] += A[i][j] * tmp[i]

    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (row-major m x n)
    # rcx = x (n elements)
    # r8  = y (n elements)
    # r9  = tmp (m elements)
    #
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rbp = tmp
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %rbp

    # Step 1: Zero out y[0..n-1]
    # y is in rbx, n is in r13
    # Use movapd with zeroed XMM register
    pxor    %xmm0, %xmm0
    movq    %r13, %rcx          # loop counter
zero_loop:
    movapd  %xmm0, (%rbx,%rcx,8)
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      zero_loop

    # Step 2: Outer loop over rows i = 0..m-1
    # r14 = A, r15 = x, rbx = y, rbp = tmp
    # We'll use r12 as the row counter
    movq    $0, %rax            # i = 0
row_loop:
    # A row i starts at A + i*n, i.e., r14 + rax*r13*8
    # Let's compute the pointer to the start of row i
    # row_start = r14 + rax * r13 * 8
    # We can use imul or shifts; let's use lea with imul
    # Actually, let's precompute the base pointer for the row
    # row_base = r14 + (rax * r13 * 8)
    # We'll use a register for this. Let's use r11 (caller-saved, but we don't need to preserve)
    # Wait, r11 is caller-saved. Let me use a callee-saved one or just be careful.
    # Let's use r10 (caller-saved) for row_base.
    # Actually, let me just compute it directly.
    
    # row_base = A + i * n * 8
    # We can do: lea with index
    # But x86-64 doesn't allow 64-bit scale > 8 in addressing.
    # So: row_base = r14 + (rax * r13) * 8
    # Let's compute row_idx = rax * r13 (this is the linear offset in doubles)
    # Then row_base = r14 + row_idx * 8

    # Compute row_offset_doubles = i * n
    movq    %r13, %r10
    mulq    %rax                # r10 = i * n (rax gets low, rdx:r10 gets full, but we only care about r10 if no overflow)
    # Wait, mulq puts result in rdx:rax. So r10 is lost. Let me fix this.
    # Actually: mulq r13 means rax = rax * r13, rdx = high part.
    # So after: rax = i * n (low 64 bits), rdx = high 64 bits.
    # Since i < m and n is such that m*n fits in 64 bits (reasonable assumption), rdx should be 0.
    # But to be safe, let's just use it.
    # Actually, let me redo this more carefully.
    
    # Let me use a different approach. Let me save i in a callee-saved register.
    # We already have r12 = m. Let me use r11 for i? No, r11 is caller-saved.
    # Let me restructure. I'll use r14 for A, and compute row pointer.
    
    # Let me just re-do the register allocation more carefully.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, rbp, r12-r15
    
    # Let me use:
    # r12 = m
    # r13 = n  
    # r14 = A
    # r15 = x
    # rbx = y
    # rbp = tmp
    # rax = i (current row)
    # r10 = row_base pointer (A + i*n*8)
    # rcx = j (inner loop counter)
    
    # Compute row_base:
    # row_idx = i * n
    # row_base = r14 + row_idx * 8
    movq    %rax, %r11          # r11 = i
    movq    %r13, %r10
    imulq   %r11, %r10          # r10 = i * n
    leaq    (%r14, %r10, 8), %r10   # r10 = A + i*n*8 = start of row i
    
    # Step 2a: Compute tmp[i] = dot product of row i and x
    # dot = 0
    pxor    %xmm1, %xmm1        # xmm1 = 0.0 (accumulator)
    movq    $0, %rcx            # j = 0
dot_loop:
    # load A[i][j] = *(r10 + j*8)
    # load x[j] = *(r15 + j*8)
    movsd   (%r10, %rcx, 8), %xmm2
    movsd   (%r15, %rcx, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      dot_loop
    
    # Store tmp[i] = xmm1
    # tmp is at rbp, index i is in r11
    movsd   %xmm1, (%rbp, %r11, 8)
    
    # Step 2b: For each column j, y[j] += A[i][j] * tmp[i]
    # tmp[i] is now in xmm1. Let's keep it loaded.
    # We need to iterate j = 0..n-1
    movq    $0, %rcx
update_loop:
    # load A[i][j]
    movsd   (%r10, %rcx, 8), %xmm2
    # multiply by tmp[i] (xmm1)
    mulsd   %xmm1, %xmm2
    # add to y[j]
    # y[j] is at rbx + j*8
    addsd   %xmm2, (%rbx, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      update_loop
    
    # Next row
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      row_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
