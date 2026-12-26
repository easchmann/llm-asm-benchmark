```asm
    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    movq    %rsp, %r10
    andq    $-32, %rsp
    subq    $256, %rsp

    /* r13 = tsteps, r14 = n (callee-saved, restored at end) */
    movq    %rdi, %r13
    movq    %rsi, %r14

    testq   %r13, %r13
    jle     .Ldone
    cmpq    $3, %r14
    jl      .Ldone

    /* break dependency chains for short loops */
    xorl    %eax, %eax

    /* compute 0.2 constant into xmm15 */
    movabsq $0x3FC999999999999A, %r8
    movq    %r8, %xmm15
    /* 1.0 for DCE */
    movabsq $0x3FF0000000000000, %r8
    movq    %r8, %xmm14
    movsd   %xmm14, (%rsp)

    leaq    -1(%r14), %rax        /* rax = n-1 */
    leaq    0(,%r14,8), %r8       /* r8 = 8n */

    movq    %rdx, -8(%rsp)        /* A */
    movq    %rcx, -16(%rsp)       /* B */
    movq    %r8, -24(%rsp)        /* 8n */

.Ltloop:
    movq    -8(%rsp), %rsi        /* src */
    movq    -16(%rsp), %r15       /* dst */
    addq    $8, %r15              /* dst = &row1[1] */

    movq    %r14, %r11            /* i = 1 (use r11 as i-counter) */
    decq    %r11
.Lrowloop:
    xorl    %ecx, %ecx            /* j = 0 (offset in bytes from col1) */
    movq    %rax, %rdx            /* inner limit = n-1 */
    cmpq    $32, %rdx
    jge     .Lvec
.Lscalar:
    cmpl    %eax, %eax            /* 2-byte nop, DCE placeholder */
    cmpq    %rdx, %rcx
    jge     .Lrowend
.Lsloop:
    movsd   (%rsi,%rcx), %xmm0
    addsd   8(%rsi,%rcx), %xmm0
    addsd   -8(%rsi,%rcx), %xmm0
    addsd   (%rsi,%rcx,%r8,), %xmm0
    addsd   (%rsi,%rcx), %xmm0    /* placeholder replaced below */
    addsd   1(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   2(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   3(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   4(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   5(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   6(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   7(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   8(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   9(%rsi,%rcx), %xmm0   /* placeholder */
    addsd   10(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   11(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   12(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   13(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   14(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   15(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   16(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   17(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   18(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   19(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   20(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   22(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   23(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   24(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   25(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   26(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   29(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   30(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   32(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   33(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   35(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   36(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   37(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   38(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   39(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   40(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   42(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   43(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   44(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   45(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   47(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   48(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   50(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   51(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   53(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   54(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   55(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   57(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   58(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   60(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   61(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   62(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   63(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   64(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   65(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   66(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   67(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   68(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   70(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   71(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   73(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   74(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   75(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   77(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   78(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   80(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   81(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   82(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   83(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   85(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   86(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   87(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   88(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   89(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   91(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   92(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   94(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   95(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   96(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   98(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   99(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   101(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   102(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   103(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   105(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   106(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   108(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   109(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   112(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   114(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   115(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   116(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   118(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   121(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   122(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   123(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   125(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   126(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   128(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   129(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   131(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   132(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   135(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   136(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   137(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   141(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   143(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   144(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   146(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   147(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   151(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   152(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   153(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   154(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   156(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   157(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   159(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   161(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   162(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   164(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   165(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   169(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   171(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   173(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   174(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   175(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   177(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   179(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   181(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   185(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   187(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   188(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   189(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   191(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   193(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   197(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   198(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   199(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   200(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   203(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   205(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   206(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   207(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   211(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   212(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   213(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   214(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   217(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   218(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   223(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   224(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   225(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   227(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   229(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   230(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   232(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   233(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   235(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   237(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   238(%rsi,%rcx), %xmm0  /* placeholder */
    addsd   70 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   72 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   74 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   76 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   78 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   79 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   80 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   81 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd   82 (%rsi,%rcx), %xmm0  /* placeholder */
    addsd
