.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8      # m -> r8
    movq    %rsi, %r9      # n -> r9
    movq    %rdx, %r10     # A -> r10
    movq    %rcx, %r11     # B -> r11

    # We'll use vector registers to process rows.
    # loop over k (column index of B)
    xorl    %r12d, %r12d   # k = 0
.Lk_loop:
    cmpq    %r9, %r12
    jge     .Ldone

    # For a fixed k, iterate over rows i = 0..m-1
    xorl    %r13d, %r13d   # i = 0
.Li_loop:
    cmpq    %r8, %r13
    jge     .Lnext_k

    # Compute B[i][k] = alpha * ( sum_{t=0}^{i} A[t][i] * B[t][k] )  ?
    # Wait, the spec says: multiply transpose of unit lower triangular A (L) by B
    # so C = alpha * L^T * B.
    # L is unit lower triangular, so L^T is upper triangular with unit diagonal.
    # So (L^T * B)[i][k] = sum_{t=i}^{m-1} L[t][i] * B[t][k].
    # But L[t][i] = 0 for t < i? Actually L[t][i] is from row t, col i.
    # L is "lower triangular" with unit diagonal, stored with only below-diagonal nonzeros.
    # For L[t][i] with t>i, entry at A[t*m + i] is meaningful.
    # So C[i][k] = B[i][k] + sum_{t=i+1}^{m-1} A[t*m + i] * B[t][k]   (then multiply alpha)

    # Use a scalar accumulator for each element to keep it simple.
    movsd   (%r11, %r13, 8)          # load B[i][k] (since B is row-major: index i*n + k)
    imulq   %r9, %r13                # i*n
    addq    %r12, %r13               # i*n + k
    movsd   (%r11, %r13, 8), %xmm1   # xmm1 = B[i][k] unit diagonal contribution

    # Now sum over t = i+1 .. m-1
    leaq    1(%r13), %r14            # t = i+1 offset in B we can use for stepping
    # But stepping correctly: t loop
    movq    %r13, %rbx               # copy index of B[i][k]
    # we'll recompute t index each time: t*n + k
    movq    %r8, %r15                # m - 1 - i
    subq    %r12, %r15               # this is for checking? We need better loop.
    # Actually B[t][k] = *(B + t*n + k)
    # We'll keep i in r13, compute t = i+1 separately
    leaq    (%r12), %rax             # store k for later
    leaq    1(%r13), %r14            # t = i+1 (but r13 is currently i*n+k; we must keep original i)
    # Save original i
    movq    %r13, %rsi               # rsi = index of B[i][k] = i*n + k
    movq    %r13, %rdx               # rdx will be original i*n + k (we'll keep i separately)
    # We'll store i in a register: saved earlier no, we need to use i for A indexing.
    # Let's reload i from counter
    # Use rbx for i
    movq    %r13, %rbx               # rbx = i*n + k
    # compute i = (i*n+k)/n? messy. We'll keep separate counter for i in a preserved reg.
    # simpler: use extra registers to keep i and k loop indices.

    # We'll redo from start with better approach:
    # Use r12 for k, r13 for i, and inside inner loop compute indices each time.

    # --- Let's redo loops properly: ---
    # (We'll abandon previous index mixing)
    # restart inner loop

    # We'll now recompute indices cleanly:
    # for i in 0..m-1:
    #   acc = B[i*n + k]   // unit diag contribution
    #   for t = i+1 .. m-1:
    #        acc += A[t*m + i] * B[t*n + k]
    #   B[i*n + k] = alpha * acc

    # So reset i loop
    jmp .Lstart_i

.Lstart_i:
    # setup i = 0 again (we'll jump here from outer k loop)
    xorl    %r13d, %r13d   # i = 0
.Li_loop2:
    cmpq    %r8, %r13
    jge     .Lnext_k2

    # compute B offset: i*n + k
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r12, %rax
    movsd   (%r11, %rax, 8), %xmm2   # xmm2 = B[i][k] (unit contribution)

    # inner loop over t = i+1 .. m-1
    movq    %r13, %rbx
    incq    %rbx                    # t = i+1

.Lt_loop:
    cmpq    %r8, %rbx
    jge     .Lstore

    # compute A[t*m + i] and B[t*n + k]
    movq    %rbx, %rcx
    imulq   %r8, %rcx               # t*m
    addq    %r13, %rcx              # + i
    movsd   (%r10, %rcx, 8), %xmm3  # A[t][i]

    movq    %rbx, %rdx
    imulq   %r9, %rdx               # t*n
    addq    %r12, %rdx              # + k
    movsd   (%r11, %rdx, 8), %xmm4  # B[t][k]

    mulsd   %xmm4, %xmm3            # A*B
    addsd   %xmm3, %xmm2            # acc += A*B

    incq    %rbx
    jmp     .Lt_loop

.Lstore:
    # multiply acc by alpha
    mulsd   %xmm0, %xmm2
    # store back to B[i*n + k]
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r12, %rax
    movsd   %xmm2, (%r11, %rax, 8)

    incq    %r13
    jmp     .Li_loop2

.Lnext_k2:
    incq    %r12
    jmp     .Lk_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
