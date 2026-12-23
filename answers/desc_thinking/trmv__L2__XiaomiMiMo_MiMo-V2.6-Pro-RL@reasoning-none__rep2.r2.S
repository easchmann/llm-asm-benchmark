// trmv: y = L*x, L lower triangular n x n row-major, entries j<=i used.
// rdi = n, rsi = L, rdx = x, rcx = y
// Algorithm: for i = 0..n-1: y[i] = sum_{j=0..i} L[i,j]*x[j]

.globl trmv
.text

trmv:
    testl   %edi, %edi
    jle     .Lret
    // edi = n
    // rsi = L, rdx = x, rcx = y
    // r8  = i (outer)
    // r9  = j (inner)
    // r11 = i*n (offset into L)
    // xmm0 = acc
    // xmm1 = scratch

    xorl    %r8d, %r8d            // i = 0
.Li:
    cmpl    %edi, %r8d
    jge     .Lret

    // rax = i*n
    movl    %r8d, %eax
    imull   %edi, %eax
    movslq  %eax, %r11
    leaq    (%rsi, %r11, 8), %r11   // r11 = &L[i][0]

    vxorpd  %xmm0, %xmm0, %xmm0    // acc = 0
    xorl    %r9d, %r9d              // j = 0
.Lj:
    cmpl    %r8d, %r9d
    jg      .Ljdone

    // load L[i][j] and x[j]
    movslq  %r9d, %rax
    vmovsd  (%r11, %rax, 8), %xmm1   // L[i][j]
    vmulsd  (%rdx, %rax, 8), %xmm1, %xmm1  // * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0

    incl    %r9d
    jmp     .Lj
.Ljdone:

    movslq  %r8d, %rax
    vmovsd  %xmm0, (%rcx, %rax, 8)    // y[i] = acc

    incl    %r8d
    jmp     .Li

.Lret:
    ret

