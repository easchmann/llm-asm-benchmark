    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    # broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (number of vector columns)
    movq    %rsi, %r12
    andq    $-4, %r12

    # r9 = i = 0
    xorl    %r9d, %r9d

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = B + 8*n*i
    movq    %rcx, %r8
    imulq   %rsi, %r9
    leaq    (%r8,%r9,8), %r8
    # restore i
    xorl    %r9d, %r9d   # keep i in r9? Actually we need it; we'll re-load.
    # Better: save i in rbx? but rbx used for j. We'll recompute.
    # Let's use a separate approach: keep i in r9 for the loop.

    # hold i in r9, but r8 as B+i row needs it
    # We'll redo address calc properly:
    # r9 currently i; we must compute B+i*n*8
    movq    %rcx, %r8    # base B
    movq    %r9, %rax    # i
    imulq   %rsi, %rax   # i*n
    leaq    (%r8,%rax,8), %r8    # B + i*n*8

    # for k = i+1 .. m-1
    movq    %r9, %r11    # k = i
    incq    %r11         # k = i+1

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    #rax = A + 8*(k*m + i)
    movq    %r11, %rax   # k
    imulq   %rdi, %rax   # k*m
    addq    %r9, %rax    # + i
    leaq    (%rdx,%rax,8), %rax   # A[k*m+i]
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r10 = B + 8*n*k
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax   # k*n
    leaq    (%r10,%rax,8), %r10

    # vector part: for j=0; j<r12; j+=4
    xorl    %ebx, %ebx   # j=0

.Lvec_loop:
    cmpq    %r12, %rbx
    jge     .Lscalar_tail

    vmovupd (%r10,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_tail:
    # scalar tail j = r12 .. n-1
.Lscalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    # B[i][j] += A[k][i] * B[k][j]
    movsd   (%r10,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r8,%rbx,8), %xmm3
    movsd   %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscalar_loop

.Lnext_k:
    incq    %r11
    jmp     .Lk_loop

.Lscale_row:
    # scale row i by alpha (vector part)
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
    .size trmm, .-trmm
