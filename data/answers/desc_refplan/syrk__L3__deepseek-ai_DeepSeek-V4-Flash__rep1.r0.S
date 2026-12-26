    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

syrk:
    pushq   %rbx
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & -4  (vector iterations * 4)

    xorl    %edx, %edx          # i = 0 (rdx reused as row index i)
    movq    %rcx, %r8           # r8 = &A[i][0] (current row i)
    movq    %rdx, %r9           # r9 will hold &C[i][0] later; init not needed now

.Lrow_loop:
    cmpq    %rdi, %rdx          # i < n ?
    jge     .Ldone

    # set r9 = C + i*n*8
    movq    %rdx, %rax
    imulq   %rdi, %rax          # rax = i*n
    leaq    (%rdx,%rax,8), %r9  # r9 = C + (i*n)*8  (actually C + i*n*8; careful)
    # Actually we need C + i*n*8. We'll compute separately:
    movq    %rdx, %rax
    imulq   %rdi, %rax          # i*n
    salq    $3, %rax
    addq    %rdx, %rax          # rax = C + i*n*8  (rdx still holds C base? but we clobbered rdx)
    # rdx was i, but we used rdx as base? We'll fix: keep base C in r12? We'll recompute.

    # The above is messy; let's keep C base in r12 (callee-saved) to avoid confusion.
    # We'll use:
    # r12 = C base, r13 = A base (also callee-saved)
    movq    %rdx, %r12          # save C base in r12 (will clobber later)
    movq    %rcx, %r13          # save A base in r13

    # compute r9 = C + i*n*8
    movq    %rdx, %rax
    imulq   %rdi, %rax          # i*n
    leaq    (%r12,%rax,8), %r9  # r9 = C + i*n*8

    # inner j loop
    xorl    %r11d, %r11d        # j = 0
    movq    %r8, %r9_row_i      # store row i pointer (will clobber r9 later; save temporarily)
    # Actually r9 is C row pointer; we need separate pointer for A row j.
    # We'll keep row i A pointer in r8 (as planned), row j pointer in r10.

.Lj_loop:
    cmpq    %rdx, %r11          # j <= i ?
    jg      .Lnext_i

    # compute A row j pointer = A + j*m*8
    movq    %r11, %rax
    imulq   %rsi, %rax          # j*m
    salq    $3, %rax
    addq    %r13, %rax          # rax = &A[j][0]
    movq    %rax, %r10

    # dot product: sum_{k=0..m-1} A[i][k]*A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2  # acc = 0
    xorl    %eax, %eax           # k = 0
    cmpq    %rbx, %rax
    jge     .Lscalar

.Lvec:
    # vector loop: load 4 doubles from row i and row j
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec

    # reduce ymm2 to scalar (sum all 4 lanes)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3         # d in xmm3 (low 64 bits of xmm2)

    # scalar tail
.Lscalar:
    cmpq    %rsi, %rax
    jge     .Lend_dot
.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm4
    vmovsd  (%r10,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_loop
.Lend_dot:
    # now xmm3 = d

    # C[i][j] = beta*C[i][j] + alpha*d
    vmovsd  (%r9,%r11,8), %xmm4   # C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4   # beta*C
    vmulsd  %xmm0, %xmm3, %xmm3   # alpha*d
    vaddsd  %xmm4, %xmm3, %xmm3   # sum
    vmovsd  %xmm3, (%r9,%r11,8)   # store

    # next j
    incq    %r11
    # advance row j pointer? In this implementation we recompute each time, so no need.
    jmp     .Lj_loop

.Lnext_i:
    # increment i, advance row i pointer
    incq    %rdx
    addq    $8, %r8              # A row size is m*8, but we just advance by 8? No, it's m*8.
    # Actually row stride is m*8, so we need to add m*8.
    # Fix: we'll use r8 as row i pointer; compute adjacency: addq %rsi, %r8? No, it's bytes.
    # We'll compute: r8 += m*8.
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
