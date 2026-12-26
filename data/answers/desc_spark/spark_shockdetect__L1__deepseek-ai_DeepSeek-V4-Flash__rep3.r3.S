    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

// void spark_shockdetect(long n, const double *q, double tiny, long *shock)
// rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Allocate space for c array: (n+2) doubles
    leaq    2(%rdi), %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8              // r8 = base of c[]

    // Compute c[j] for j = -1 .. n
    // Index: cell index j -> q[7*(j+1) + v]
    // c stored as c[ j+1 ] in the allocated array
    movq    $-1, %r9               // j
    leaq    -1(%rdi), %r10         // n-1
.Lc_loop:
    // byte offset for q[7*(j+1)]
    leaq    1(%r9), %rax           // j+1
    imulq   $7, %rax, %rax
    shlq    $3, %rax               // *8

    movsd   (%rsi,%rax), %xmm1     // rho
    movsd   24(%rsi,%rax), %xmm2   // p
    movsd   40(%rsi,%rax), %xmm3   // gamma

    // rho_max = max(rho, tiny)
    comisd  %xmm0, %xmm1
    jbe     .Luse_tiny
    movapd  %xmm1, %xmm4
    jmp     .Lrho_ready
.Luse_tiny:
    movapd  %xmm0, %xmm4
.Lrho_ready:

    mulsd   %xmm3, %xmm2           // gamma*p
    divsd   %xmm4, %xmm2           // /rho_max
    sqrtsd  %xmm2, %xmm2

    // store to c[j+1]
    leaq    1(%r9), %rax
    movsd   %xmm2, (%r8,%rax,8)

    incq    %r9
    cmpq    %r10, %r9
    jle     .Lc_loop

    // main loop i = 0 .. n-1
    xorq    %r11, %r11
.Lmain_loop:
    cmpq    %rdi, %r11
    jge     .Ldone

    // Load p[i-1], p[i], p[i+1]
    leaq    -1(%r11), %rax         // i-1
    leaq    2(%r11), %rbx          // i+2 = (i+1)+1 for q indexing helper

    // p[i-1]: q[7*(i) + 3]
    leaq    (%rax), %rcx
    addq    $1, %rcx               // i
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm1

    // p[i]: q[7*(i+1) + 3]
    leaq    1(%r11), %rcx
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm2

    // p[i+1]: q[7*(i+2) + 3]
    leaq    2(%r11), %rcx
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm3

    // pmin
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm4           // pmin

    // cmin: c[i-1], c[i], c[i+1]
    // c[ (i-1)+1 ] = c[i], c[i+1], c[i+2]
    leaq    (%r11), %rcx           // i (offset for c[i])
    movsd   (%r8,%rcx,8), %xmm5    // c[i-1]
    leaq    1(%r11), %rcx
    movsd   (%r8,%rcx,8), %xmm6    // c[i]
    leaq    2(%r11), %rcx
    movsd   (%r8,%rcx,8), %xmm7    // c[i+1]

    minsd   %xmm6, %xmm5
    minsd   %xmm7, %xmm5           // cmin

    // div = 0.5*(u[i+1] - u[i-1])
    // u[i-1]: q[7*i + 1]
    leaq    (%rax), %rcx
    addq    $1, %rcx               // i
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   8(%rsi,%rcx), %xmm6    // u[i-1]

    // u[i+1]: q[7*(i+2) + 1]
    leaq    2(%r11), %rcx
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   8(%rsi,%rcx), %xmm7    // u[i+1]

    subsd   %xmm6, %xmm7
    mulsd   .Lhalf(%rip), %xmm7    // div

    // grad = |0.5*(p[i+1] - p[i-1])|
    // reload p[i-1] (still have p[i+1] in xmm3)
    leaq    (%rax), %rcx
    addq    $1, %rcx
    imulq   $7, %rcx, %rcx
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm6   // p[i-1]
    subsd   %xmm6, %xmm3           // p[i+1]-p[i-1]
    mulsd   .Lhalf(%rip), %xmm3
    andpd   .Labsmask(%rip), %xmm3

    // test grad >= 0.5*pmin
    movapd  %xmm4, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    comisd  %xmm6, %xmm3
    jb      .Lset_zero

    // test -(0.1*cmin) >= div  <=>  div <= -0.1*cmin
    movapd  %xmm5, %xmm6
    mulsd   .Lneg01(%rip), %xmm6
    comisd  %xmm6, %xmm7
    jb      .Lset_zero

    movq    $1, (%rdx,%r11,8)
    jmp     .Lnext

.Lset_zero:
    movq    $0, (%rdx,%r11,8)

.Lnext:
    incq    %r11
    jmp     .Lmain_loop

.Ldone:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lhalf:      .double 0.5
.Lneg01:     .double -0.1
.Labsmask:   .quad 0x7FFFFFFFFFFFFFFF
