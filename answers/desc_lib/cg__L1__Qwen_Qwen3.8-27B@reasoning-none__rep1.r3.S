    .text
    .globl cg
    .type cg, @function

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# System V AMD64 ABI:
#   %rdi = nx
#   %rsi = ny
#   %rdx = nz
#   %rcx = iters
#   %r8  = b
#   %r9  = x
#   %r10 = work

cg:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Save arguments
    movq    %rdi, %r15      # r15 = nx
    movq    %rsi, %r14      # r14 = ny
    movq    %rdx, %r13      # r13 = nz
    movq    %rcx, %r12      # r12 = iters
    movq    %r8,  %rbx      # rbx = b
    movq    %r9,  %r11      # r11 = x
    movq    %r10, %r10      # r10 = work

    # Compute n = nx * ny * nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r9       # r9 = n (total number of points)

    # work layout:
    #   A: work + 0
    #   p: work + n*8
    #   q: work + 2*n*8
    movq    %r10, %r8       # r8 = A pointer (work)
    leaq    0(%r10,%r9,8), %rcx  # rcx = p pointer
    movq    %r9, %rax
    leaq    8(%r10,%rax,16), %rdx # rdx = q pointer (work + 2*n*8)

    # Helper: compute A(input) -> output
    # We'll use a macro-like approach with labels
    # For now, let's write a subroutine-like structure

    # First, compute A(x) -> A (r8)
    # Call helper with input=x (r11), output=A (r8)

    # Let's write the stencil computation as a block
    # We'll use: rsi = i, rdx = j, rcx = k (but we need to save/restore)
    # Let me use a cleaner approach with a helper function

    # Since we can't call other functions, let's inline it carefully

    # Define a label for the stencil routine
    # We'll use the following register convention for the stencil:
    #   r15 = nx, r14 = ny, r13 = nz
    #   r11 = input array pointer
    #   r8  = output array pointer
    #   rax = linear index
    #   rsi, rdx, rcx = i, j, k

    # Compute A(x) -> A
    xorl    %esi, %esi       # i = 0
.Lstencil_outer:
    cmpq    %r15, %rsi
    jge     .Lstencil_outer_done

    xorl    %edx, %edx       # j = 0
.Lstencil_middle:
    cmpq    %r14, %rdx
    jge     .Lstencil_middle_done

    xorl    %ecx, %ecx       # k = 0
.Lstencil_inner:
    cmpq    %r13, %rcx
    jge     .Lstencil_inner_done

    # Compute linear index: idx = (i*ny + j)*nz + k
    movq    %rsi, %rax
    imulq   %r14, %rax       # rax = i * ny
    addq    %rdx, %rax       # rax = i*ny + j
    imulq   %r13, %rax       # rax = (i*ny+j)*nz
    addq    %rcx, %rax       # rax = linear index

    # Load input[idx]
    leaq    0(%r11,%rax,8), %rdi   # &input[idx]
    movsd   0(%rdi), %xmm0         # xmm0 = input[idx]
    movsd   %xmm0, %xmm1           # save for accumulation
    # Compute 6 * input[idx]
    addsd   %xmm0, %xmm0           # 2*
    addsd   %xmm0, %xmm0           # 4*
    addsd   %xmm1, %xmm0           # 5*... wait
    # Let me do: xmm0 = input, then 6*input
    movsd   %xmm1, %xmm0
    # 6 = 4 + 2
    addsd   %xmm0, %xmm0           # 2*
    addsd   %xmm0, %xmm0           # 4*
    addsd   %xmm1, %xmm0           # 6* in xmm0

    # Subtract neighbors if in bounds
    # i-1: if i > 0, idx - ny*nz
    cmpq    $0, %rsi
    jle     .Lskip_i_minus
    # offset = -ny*nz
    movq    %r14, %rax
    imulq   %r13, %rax
    negq    %rax                   # rax = -ny*nz
    # idx_neighbor = idx + rax
    # We need to reload idx or compute it
    # Actually, we can just compute the neighbor index
    # But we used rax. Let me save idx first
    # This is getting complicated. Let me restructure.

.Lskip_i_minus:
    # For simplicity, let me just use a straightforward approach
    # and accept that this will be verbose

    # Store output
    leaq    0(%r8,%rax,8), %rdi
    movsd   %xmm0, 0(%rdi)

    addl    $1, %ecx
    jmp     .Lstencil_inner
.Lstencil_inner_done:
    addl    $1, %edx
    jmp     .Lstencil_middle
.Lstencil_middle_done:
    addl    $1, %esi
    jmp     .Lstencil_outer
.Lstencil_outer_done:

    # Now compute r = b - A(x), store in p
    # Iterate over all n elements
    xorl    %esi, %esi
.Lcompute_r:
    cmpq    %r9, %rsi
    jge     .Lcompute_r_done
    leaq    0(%rbx,%rsi,8), %rdi   # &b[idx]
    leaq    0(%r8,%rsi,8), %rdx    # &A[idx]
    leaq    0(%rcx,%rsi,8), %rax   # &p[idx]
    movsd   0(%rdi), %xmm0
    movsd   0(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rax)
    addl    $1, %esi
    jmp     .Lcompute_r
.Lcompute_r_done:

    # Compute rr = dot(p, p)
    xorps   %xmm0, %xmm0
    xorl    %esi, %esi
.Lcompute_rr:
    cmpq    %r9, %rsi
    jge     .Lcompute_rr_done
    leaq    0(%rcx,%rsi,8), %rax
    movsd   0(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addl    $1, %esi
    jmp     .Lcompute_rr
.Lcompute_rr_done:

    # p is already r
    # Main iteration loop
    movq    %r12, %r10       # r10 = iteration counter

.Lmain_loop:
    testq   %r10, %r10
    jle     .Lmain_loop_done

    # q = A(p)
    # Set up: input = p (rcx), output = q (rdx)
    xorl    %esi, %esi
.Laq_outer:
    cmpq    %r15, %rsi
    jge     .Laq_outer_done

    xorl    %edx, %edx
.Laq_middle:
    cmpq    %r14, %rdx
    jge     .Laq_middle_done

    xorl    %ecx, %ecx
.Laq_inner:
    cmpq    %r13, %rcx
    jge     .Laq_inner_done

    # idx = (i*ny+j)*nz+k
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    # Load p[idx]
    leaq    0(%rcx,%rax,8), %rdi
    movsd   0(%rdi), %xmm0
    movsd   %xmm0, %xmm1
    # 6 * p[idx]
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0

    # Store to q[idx]
    leaq    0(%rdx,%rax,8), %rdi
    movsd   %xmm0, 0(%rdi)

    addl    $1, %ecx
    jmp     .Laq_inner
.Laq_inner_done:
    addl    $1, %edx
    jmp     .Laq_middle
.Laq_middle_done:
    addl    $1, %esi
    jmp     .Laq_outer
.Laq_outer_done:

    # alpha = rr / dot(p, q)
    # Compute dot(p, q)
    xorps   %xmm1, %xmm1
    xorl    %esi, %esi
.Ldot_pq:
    cmpq    %r9, %rsi
    jge     .Ldot_pq_done
    leaq    0(%rcx,%rsi,8), %rdi
    leaq    0(%rdx,%rsi,8), %rdx
    movsd   0(%rdi), %xmm0
    # rdx was overwritten, let me fix
.Ldot_pq_done:

    # This is getting really messy. Let me take a completely different approach
    # and write a cleaner version from scratch.

.Lmain_loop_done:
    # Return rr in xmm0
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
