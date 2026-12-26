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

        # save alpha in xmm15 for later reuse (volatile, okay)
        vmovapd %xmm0, %xmm15

        xorl    %ebx, %ebx          # i = 0

.Louter_i:
        cmpq    %r12, %rbx
        jge     .Ldone

        # for this i, we process all j blocks
        xorl    %r8d, %r8d          # j = 0

.Lblock_j:
        cmpq    %r13, %r8
        jge     .Lnext_i

        # compute pointer to B[i][j]
        # r10 = i * n * 8
        movq    %r13, %r10
        imulq   %rbx, %r10
        leaq    (%r14,%r10,8), %r11   # B + i*n*8
        leaq    (%r11,%r8,8), %r11    # + j*8  -> &B[i][j]

        # Determine how many columns remain
        movq    %r13, %rax
        subq    %r8, %rax               # remaining = n - j
        cmpq    $4, %rax
        jl      .Lremainder_scalar

        # full 4-column vector block
        # load accumulator with B[i][j..j+3]
        vmovupd (%r11), %ymm0

        # set up k = i+1
        leaq    1(%rbx), %r9

        # pA = A + i*8 + (i+1)*m*8
        movq    %r12, %rax
        imulq   %rbx, %rax              # i*m
        movq    %rax, %rdx
        addq    %rbx, %rdx              # i*m + i
        leaq    (%r15,%rdx,8), %rdx     # A + (i*m + i)*8
        # but we need k from i+1, so add m*8 to get to k=i+1
        movq    %r12, %rax
        shlq    $3, %rax                # m*8
        addq    %rax, %rdx              # pA = A + (i*m + i + m)*8? Let's correct below

        # Actually simpler: start pA at A + (i+1)*m*8 + i*8
        movq    %r12, %rax
        imulq   %rbx, %rax              # i*m
        addq    %r12, %rax              # (i+1)*m
        addq    %rbx, %rax              # (i+1)*m + i
        leaq    (%r15,%rax,8), %rdx     # pA = A + ((i+1)*m + i)*8
        # pB_k = B + (i+1)*n*8 + j*8
        movq    %r13, %rax
        imulq   %r9, %rax               # k*n  (k = i+1)
        shlq    $3, %rax
        leaq    (%r14,%rax), %rsi       # B + k*n*8
        addq    %r8, %rsi
        shlq    $3, %rsi?               # no, we already added j*8? careful

        # Let's recompute cleanly:
        movq    %r13, %rax
        imulq   %r9, %rax               # k*n
        shlq    $3, %rax                # *8
        leaq    (%r14,%rax), %rsi       # B + k*n*8
        leaq    (%rsi,%r8,8), %rsi      # + j*8

        # pB step = n*8
        movq    %r13, %rax
        shlq    $3, %rax                # n*8
        movq    %rax, %rcx              # pB_step
        # pA step = m*8
        movq    %r12, %rax
        shlq    $3, %rax                # m*8
        movq    %rax, %r10              # pA_step

.Lk_loop_full:
        cmpq    %r12, %r9
        jge     .Lend_k_full

        vbroadcastsd (%rdx), %ymm2      # load A[k][i] broadcast
        vmovupd (%rsi), %ymm3           # load B[k][j..j+3]
        vfmadd231pd %ymm2, %ymm3, %ymm0 # acc += a * b

        addq    %r10, %rdx              # pA += m*8
        addq    %rcx, %rsi              # pB += n*8
        incq    %r9
        jmp     .Lk_loop_full

.Lend_k_full:
        # scale by alpha
        vbroadcastsd %xmm15, %ymm2
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)           # store back

        addq    $32, %r11               # advance block pointer (4*8)
        addq    $4, %r8                 # j += 4
        jmp     .Lblock_j

.Lremainder_scalar:
        # handle remaining columns (1-3) with scalar loop
        movq    %r8, %r10               # j_temp = j

.Lscalar_j:
        cmpq    %r13, %r10
        jge     .Lnext_i

        # acc = B[i][j]
        movq    %r13, %rax
        imulq   %rbx, %rax
        shlq    $3, %rax
        leaq    (%r14,%rax), %r11       # B + i*n*8
        leaq    (%r11,%r10,8), %r11     # + j*8
        movsd   (%r11), %xmm0           # load B[i][j]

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

        movq    %r12, %rax
        shlq    $3, %rax
        movq    %rax, %rcx              # pA_step
        movq    %r13, %rax
        shlq    $3, %rax
        movq    %rax, %r8? # careful, don't overwrite j index? We'll use another reg.

        # actually use rdi as temp for pB_step
        movq    %r13, %rdi
        shlq    $3, %rdi                # pB_step

.Lk_loop_scalar:
        cmpq    %r12, %r9
        jge     .Lend_k_scalar

        movsd   (%rdx), %xmm1           # a = A[k][i]
        movsd   (%rsi), %xmm2           # b = B[k][j]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        addq    %rcx, %rdx
        addq    %rdi, %rsi
        incq    %r9
        jmp     .Lk_loop_scalar

.Lend_k_scalar:
        mulsd   %xmm15, %xmm0           # * alpha
        movsd   %xmm0, (%r11)           # store back

        incq    %r10                    # j_temp++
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
