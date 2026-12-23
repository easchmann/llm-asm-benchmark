        .text
        .globl  trmm
        .type   trmm, @function

trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          # m
        movq    %rsi, %r13          # n
        movq    %rcx, %r14          # B base
        movq    %rdx, %r15          # A base

        # save alpha in xmm15 for later reuse
        vmovapd %xmm0, %xmm15

        xorl    %ebx, %ebx          # i = 0

.Louter_i:
        cmpq    %r12, %rbx
        jge     .Ldone

        xorl    %r8d, %r8d          # j = 0

.Lblock_j:
        cmpq    %r13, %r8
        jge     .Lnext_i

        # compute pointer to B[i][j]
        movq    %r13, %r10
        imulq   %rbx, %r10          # i*n
        leaq    (%r14,%r10,8), %r11 # B + i*n*8
        leaq    (%r11,%r8,8), %r11  # + j*8 -> &B[i][j]

        # determine how many columns remain
        movq    %r13, %rax
        subq    %r8, %rax           # remaining = n - j
        cmpq    $4, %rax
        jl      .Lremainder_scalar

        # full 4-column vector block
        vmovupd (%r11), %ymm0       # acc = B[i][j..j+3]

        # set up k = i+1
        leaq    1(%rbx), %r9

        # pA = A + ((i+1)*m + i)*8
        movq    %r12, %rax
        imulq   %rbx, %rax          # i*m
        addq    %r12, %rax          # (i+1)*m
        addq    %rbx, %rax          # (i+1)*m + i
        leaq    (%r15,%rax,8), %rdx

        # pB = B + (i+1)*n*8 + j*8
        movq    %r13, %rax
        imulq   %r9, %rax           # k*n
        shlq    $3, %rax            # *8
        leaq    (%r14,%rax), %rsi
        leaq    (%rsi,%r8,8), %rsi  # + j*8

        # steps
        movq    %r12, %rax
        shlq    $3, %rax            # m*8
        movq    %rax, %r10          # pA_step
        movq    %r13, %rax
        shlq    $3, %rax            # n*8
        movq    %rax, %rcx          # pB_step

.Lk_loop_full:
        cmpq    %r12, %r9
        jge     .Lend_k_full

        vbroadcastsd (%rdx), %ymm2  # load A[k][i]
        vmovupd (%rsi), %ymm3       # load B[k][j..j+3]
        vfmadd231pd %ymm2, %ymm3, %ymm0

        addq    %r10, %rdx
        addq    %rcx, %rsi
        incq    %r9
        jmp     .Lk_loop_full

.Lend_k_full:
        # scale by alpha
        vbroadcastsd %xmm15, %ymm2
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)

        addq    $32, %r11
        addq    $4, %r8
        jmp     .Lblock_j

.Lremainder_scalar:
        movq    %r8, %r10           # j_temp = j

.Lscalar_j:
        cmpq    %r13, %r10
        jge     .Lnext_i

        # acc = B[i][j]
        movq    %r13, %rax
        imulq   %rbx, %rax
        shlq    $3, %rax
        leaq    (%r14,%rax), %r11   # B + i*n*8
        leaq    (%r11,%r10,8), %r11 # + j*8
        movsd   (%r11), %xmm0

        # k = i+1
        leaq    1(%rbx), %r9

        # pA = A + ((i+1)*m + i)*8
        movq    %r12, %rax
        imulq   %rbx, %rax
        addq    %r12, %rax
        addq    %rbx, %rax
        leaq    (%r15,%rax,8), %rdx

        # pB = B + k*n*8 + j*8
        movq    %r13, %rax
        imulq   %r9, %rax
        shlq    $3, %rax
        leaq    (%r14,%rax), %rsi
        leaq    (%rsi,%r10,8), %rsi

        # steps
        movq    %r12, %rax
        shlq    $3, %rax
        movq    %rax, %rcx          # pA_step
        movq    %r13, %rax
        shlq    $3, %rax
        movq    %rax, %rdi          # pB_step

.Lk_loop_scalar:
        cmpq    %r12, %r9
        jge     .Lend_k_scalar

        movsd   (%rdx), %xmm1       # a = A[k][i]
        movsd   (%rsi), %xmm2       # b = B[k][j]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        addq    %rcx, %rdx
        addq    %rdi, %rsi
        incq    %r9
        jmp     .Lk_loop_scalar

.Lend_k_scalar:
        mulsd   %xmm15, %xmm0       # * alpha
        movsd   %xmm0, (%r11)

        incq    %r10
        jmp     .Lscalar_j

.Lnext_i:
        incq    %rbx
        jmp     .Louter_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm
