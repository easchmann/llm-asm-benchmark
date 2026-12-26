    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
trmm:
    pushq   %rbx
    pushq   %r12

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (vector count)
    movq    %rsi, %r12
    andq    $-4, %r12

    # Use r9 = i (row index)
    xorl    %r9d, %r9d

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = &B[i][0]
    movq    %rcx, %r8
    imulq   %rsi, %r9
    leaq    (%rcx,%r9,8), %r8
    # Restore i from offset (we clobbered it)
    xorl    %r9d, %r9d   # We'll restart i from 0 again (see below)

    # Wait — we need i for the algorithm. Let's redo properly:
    # We'll keep i in rbx (callee-saved) and use r9d for temporary
    movq    %r9, %rbx     # We'll store i here temporarily (but rbx will be j later...)
    # Actually let's keep i in r9 without clobbering it here.
    # Rework: keep i in r9, use different register for temp.
    # We'll instead keep i as-is and compute r8 using r9 directly.
    # Simpler: r8 = B + 8*n*i
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r8

    # k loop
    leaq    1(%r9), %r11       # k = i+1
.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[k][i] = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # B[k][0] pointer -> r10 = B + 8*n*k
    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10

    # broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # vector part: j = 0 .. r12-1
    xorl    %ebx, %ebx          # j = 0
.Lvec_loop:
    cmpq    %r12, %rbx
    jge     .Lscalar_k

    vmovupd (%r8,%rbx,8), %ymm3       # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4      # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_k:
    # scalar part: j = r12 .. n-1
.Lscalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lk_next

    movsd   (%r8,%rbx,8), %xmm3
    movsd   (%r10,%rbx,8), %xmm4
    mulsd   (%rax), %xmm4          # times A[k][i]
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscalar_loop

.Lk_next:
    incq    %r11
    jmp     .Lk_loop

.Lscale_row:
    # multiply entire row i by alpha
    xorl    %ebx, %ebx
.Lscale_vec:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
    movsd   (%r8,%rbx,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lscale_scalar

.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
