.globl atax
.type atax, @function

# ============================================================
# void atax(long m, long n,
#           const double *A, const double *x,
#           double *y, double *tmp)
# ------------------------------------------------------------
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# ============================================================
.align 32
atax:
    # ---- prologue -------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp          # keep a frame pointer (helps debug)

    # ---- argument copy -------------------------------------------
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = x
    movq    %r8,  %rbx          # rbx = y
    # r9 = tmp  (already in r9)

    # ---- 1) tmp = A * x  (size m) --------------------------------
    # tmp is zeroed
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_tmp:
    vmovupd %ymm0, (%r9,%rax)
    addq    $32, %rax
    cmpq    %r12, %rax
    jb      .Lzero_tmp

    # outer loop over rows (m)
    xorq    %rdi, %rdi          # row index i
.Lrow_loop:
    # pointers
    leaq    (%r14,%rdi,8), %rsi     # A + i*n  (will scale by n later)
    imulq   %r13, %rsi, %rsi        # rsi = A + i*n*8
    movq    %r15, %rcx              # x pointer
    movq    %r9,  %rdx              # tmp pointer
    addq    %rdi, %rdx              # tmp + i
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator

    # inner loop over columns (n), vectorised by 4
    xorq    %rax, %rax
.Lcol_vec:
    cmpq    %r13, %rax
    jae     .Lcol_scalar_entry
    vmovupd (%rsi,%rax,8), %ymm2    # A[i, j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3    # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lcol_vec

.Lcol_scalar_entry:
    # horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)           # tmp[i] = dot

    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lrow_loop

    # ---- 2) y = A^T * tmp  (size n) -------------------------------
    # zero y
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_y:
    vmovupd %ymm0, (%rbx,%rax)
    addq    $32, %rax
    cmpq    %r13, %rax
    jb      .Lzero_y

    # outer loop over rows again (m)
    xorq    %rdi, %rdi
.Lrow_loop2:
    movq    %r9, %rcx
    vmovsd  (%rcx,%rdi,8), %xmm4    # tmp[i]
    vbroadcastsd %xmm4, %ymm4       # broadcast to ymm

    leaq    (%r14,%rdi,8), %rsi
    imulq   %r13, %rsi, %rsi        # A + i*n*8
    movq    %rbx, %rdx              # y pointer

    xorq    %rax, %rax
.Lcol_vec2:
    cmpq    %r13, %rax
    jae     .Lcol_scalar2
    vmovupd (%rsi,%rax,8), %ymm2    # A[i, j..j+3]
    vmovupd (%rdx,%rax,8), %ymm3    # y[j..j+3]
    vfmadd231pd %ymm4, %ymm2, %ymm3 # y += tmp[i] * A[i,j]
    vmovupd %ymm3, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lcol_vec2

.Lcol_scalar2:
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lrow_loop2

    # ---- epilogue -------------------------------------------------
    vzeroupper
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax
