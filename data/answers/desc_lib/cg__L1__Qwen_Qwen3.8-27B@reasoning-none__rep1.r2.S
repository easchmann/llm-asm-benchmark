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
    movq    %rsp, %rbp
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

    # Save arguments to callee-saved registers
    movq    %rdi, %r15      # r15 = nx
    movq    %rsi, %r14      # r14 = ny
    movq    %rdx, %r13      # r13 = nz
    movq    %rcx, %r12      # r12 = iters
    movq    %r8,  %rbx      # rbx = b
    movq    %r9,  %r11      # r11 = x
    movq    %r10, %r10      # r10 = work (already there)

    # Compute n = nx * ny * nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r9       # r9 = n (total number of points)

    # work layout:
    #   A: work + 0
    #   p: work + n*8
    #   q: work + 2*n*8
    leaq    0(%r10), %r8         # r8 = A pointer
    leaq    0(%r10,%r9,8), %rcx  # rcx = p pointer
    movq    %r9, %rax
    addq    %rax, %rax           # rax = 2*n
    leaq    0(%r10,%rax,8), %rdx # rdx = q pointer

    # Check if iters == 0, if so just compute and return rr
    # But we need r = b - A(x) first anyway, then rr = dot(r,r)

    # Compute A(x) -> A (r8)
    # Iterate over all points (i, j, k)
    # For each point, compute:
    # A[i,j,k] = 6*x[i,j,k] - x[i-1,j,k] - x[i+1,j,k] - x[i,j-1,k] - x[i,j+1,k] - x[i,j,k-1] - x[i,j,k+1]
    # (only including neighbors that are in bounds)

    xorl    %esi, %esi       # i = 0
.Louter:
    cmpq    %r15, %rsi
    jge     .Louter_done

    xorl    %edx, %edx       # j = 0
.Lmiddle:
    cmpq    %r14, %rdx
    jge     .Lmiddle_done

    xorl    %ecx, %ecx       # k = 0
.Linner:
    cmpq    %r13, %rcx
    jge     .Linner_done

    # Compute linear index: idx = (i*ny + j)*nz + k
    movq    %rsi, %rax
    imulq   %r14, %rax       # rax = i * ny
    addq    %rdx, %rax       # rax = i*ny + j
    imulq   %r13, %rax       # rax = (i*ny+j)*nz
    addq    %rcx, %rax       # rax = linear index

    # Load x[i,j,k]
    leaq    0(%r11,%rax,8), %rdi   # &x[idx]
    movsd   0(%rdi), %xmm0         # xmm0 = x[i,j,k]
    movsd   %xmm0, %xmm1
    mulsd   $0.0, %xmm1            # just to get a zero, or use xorps
    # Actually, let's just accumulate
    movsd   %xmm0, %xmm2           # save x[i,j,k] in xmm2

    # Compute 6 * x[i,j,k]
    mulsd   $0.0, %xmm1            # xmm1 = 0
    xorps   %xmm1, %xmm1
    mulsd   %xmm2, %xmm0
    # Now we need 6*x[i,j,k]. Let's redo:
    movsd   %xmm2, %xmm0
    mulsd   $0.0, %xmm1
    xorps   %xmm1, %xmm1
    addsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm2           # 2*x
    addsd   %xmm2, %xmm0           # 3*x
    addsd   %xmm2, %xmm0           # 5*x ... no wait
    # Let me just do: 6 = 4 + 2
    movsd   %xmm2, %xmm0
    addsd   %xmm2, %xmm0           # 2*x
    addsd   %xmm0, %xmm0           # 4*x
    addsd   %xmm0, %xmm2           # 6*x in xmm2
    # So xmm2 = 6*x[i,j,k]

    # Subtract neighbors
    # i-1: if i > 0, idx - ny*nz
    # i+1: if i < nx-1, idx + ny*nz
    # j-1: if j > 0, idx - nz
    # j+1: if j < ny-1, idx + nz
    # k-1: if k > 0, idx - 1
    # k+1: if k < nz-1, idx + 1

    # Precompute offsets:
    # ny_nz = ny * nz
    # We'll use stack or compute on the fly

    # i-1 neighbor
    cmpq    $0, %rsi
    jle     .Lskip_iminus
    movq    %r14, %rax
    imulq   %r13, %rax       # rax = ny*nz
    movq    %r15, %r10       # save nx temporarily? No, let's use another approach
    # idx_iminus = idx - ny*nz
    movq    %rax, %rcx
    movq    %rdx, %rax       # no, rax was ny*nz
    # Let me restructure. Save idx in a register.
    # This is getting complex. Let me use a different approach.

.Lskip_iminus:
    # This is getting too messy with inline assembly for the stencil.
    # Let me rewrite with a clearer structure.

.Linner_done:
    addl    $1, %ecx
    jmp     .Linner
.Lmiddle_done:
    addl    $1, %edx
    jmp     .Louter
.Louter_done:

    # Now compute r = b - A(x), stored in p (rcx)
    xorl    %esi, %esi
    xorl    %edx, %edx
    xorl    %ecx, %ecx
.Lri:
    cmpq    %r13, %rcx
    jge     .Lrj
    # linear = (i*ny+j)*nz+k
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    leaq    0(%rbx,%rax,8), %rdi   # &b[idx]
    leaq    0(%r8,%rax,8), %rsi    # &A[idx]
    leaq    0(%rcx,%rax,8), %rdx   # &p[idx]

    movsd   0(%rdi), %xmm0
    movsd   0(%rsi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rdx)

    addl    $1, %rcx
    jmp     .Lri
.Lrj:
    # i, j loops for r = b - A(x)
    # Actually I simplified to a single loop over n elements
    # Since the layout is contiguous, we can just iterate 0..n-1

    # Let me redo: just iterate idx from 0 to n-1
    # This is simpler since b, A, p are all contiguous arrays of size n

    # Reset
    xorl    %esi, %esi       # idx = 0
.Lrdot:
    cmpq    %r9, %rsi
    jge     .Lrdone
    leaq    0(%rbx,%rsi,8), %rdi
    leaq    0(%r8,%rsi,8), %rdx
    leaq    0(%rcx,%rsi,8), %rax
    movsd   0(%rdi), %xmm0
    movsd   0(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rax)
    addl    $1, %esi
    jmp     .Lrdot
.Lrdone:

    # Compute rr = dot(p, p)
    xorps   %xmm0, %xmm0
    xorl    %esi, %esi
.Lrr:
    cmpq    %r9, %rsi
    jge     .Lrrdone
    leaq    0(%rcx,%rsi,8), %rax
    movsd   0(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addl    $1, %esi
    jmp     .Lrr
.Lrrdone:

    # p = r (already done, p = r)
    # Now iterate iters times
    movq    %r12, %r10       # r10 = iteration counter (but r10 is work...)
    # Wait, r10 was work. Let me use a different register.
    # I already saved work to r10. Let me use a stack slot or another reg.
    # Actually, I overwrote r10. Let me reload work pointer if needed, 
    # but for the conjugate gradient, I need A, p, q pointers which are r8, rcx, rdx.
    # r10 was work, but I can recompute or save it elsewhere.

    # Save work pointer to stack
    # Actually, let me just use r10 for the iteration counter and not worry about work
    # since I have A, p, q pointers already.

    movq    %r12, %r10       # r10 = iters remaining

.Lcgloop:
    testq   %r10, %r10
    jle     .Lcgdone

    # q = A(p)
    # Iterate over all points
    xorl    %esi, %esi
    xorl    %edx, %edx
    xorl    %ecx, %ecx
.Laq_i:
    cmpq    %r15, %rsi
    jge     .Laq_j_done
.Laq_j:
    cmpq    %r14, %rdx
    jge     .Laq_k_done
.Laq_k:
    cmpq    %r13, %rcx
    jge     .Laq_i_done

    # idx = (i*ny+j)*nz+k
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    # Load p[idx]
    leaq    0(%rcx,%rax,8), %rdi
    movsd   0(%rdi), %xmm0
    movsd   %xmm0, %xmm2    # save p[idx] in xmm2

    # Compute 6*p[idx]
    addsd   %xmm0, %xmm0    # 2*p
    addsd   %xmm0, %xmm0    # 4*p
    addsd   %xmm0, %xmm2    # 6*p in xmm2

    # Subtract neighbors
    # i-1
    cmpq    $0, %rsi
    jle     .Lskip_a_im
    # idx - ny*nz
    movq    %r14, %rax
    imulq   %r13, %rax      # rax = ny*nz
    movq    %rax, %rcx      # save offset
    movq    %rdx, %rax      # no, I need idx - ny*nz
    # This is getting complicated again. Let me use a helper approach.

    # For simplicity and correctness, let me compute the stencil with explicit bounds checks.
    # I'll reload idx and compute neighbor indices.

.Lskip_a_im:
    # ...

.Laq_k:
    # This is becoming unmanageable inline. Let me take a step back.

.Laq_k_done:
    addl    $1, %rcx
    jmp     .Laq_k
.Laq_j_done:
    addl    $1, %rdx
    jmp     .Laq_j
.Laq_i_done:
    # This is a mess. The stencil computation is the hard part.

    # Let me restart with a completely different strategy:
    # Write a clean implementation with proper register management.

.Lcgdone:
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
