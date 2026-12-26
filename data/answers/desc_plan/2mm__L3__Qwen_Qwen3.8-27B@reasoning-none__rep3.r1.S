    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save arguments
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8, -8(%rsp)   # alpha
    movq    %r9, -16(%rsp)  # beta
    movq    80(%rsp), %rbx  # tmp
    movq    88(%rsp), %rbp  # A
    movq    96(%rsp), -24(%rsp)  # B
    movq    104(%rsp), -32(%rsp) # C
    movq    112(%rsp), -40(%rsp) # D

    xorl    %eax, %eax      # i

.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    # r10 = A_i = A + i*nk*8
    movq    %r14, %r11
    imulq   %rax, %r11
    leaq    (%rbp, %r11, 8), %r10

    # r11 = tmp_i = tmp + i*nj*8
    movq    %r13, %r11
    imulq   %rax, %r11
    leaq    (%rbx, %r11, 8), %r11

    # Zero tmp_i[0..nj-1]
    leaq    (%r11, %r13, 8), %rcx
.Lzero:
    cmpq    %r11, %rcx
    jge     .Lzero_done
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    addq    $8, %r11
    jmp     .Lzero
.Lzero_done:
    # Recompute tmp_i
    movq    %r13, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx, %rcx, 8), %r11

    # k loop
    xorl    %edx, %edx
.Lk:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # a = alpha * A_i[k]
    leaq    (%r10, %rdx, 8), %rcx
    movsd   (%rcx), %xmm0
    movsd   -8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1

    # j loop
    xorl    %esi, %esi
.Lj:
    cmpq    %r13, %rsi
    jge     .Lj_done

    # &B[k][j] = B + (k*nj + j) * 8
    movq    -24(%rsp), %rdi
    movq    %r13, %rcx
    imulq   %rdx, %rcx
    addq    %rsi, %rcx
    leaq    (%rdi, %rcx, 8), %rcx

    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2

    # tmp_i[j] += xmm2
    leaq    (%r11, %rsi, 8), %rcx
    movsd   (%rcx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx)

    addq    $1, %rsi
    jmp     .Lj
.Lj_done:
    addq    $1, %rdx
    jmp     .Lk
.Lk_done:

    # Part 2
    # D_i = D + i*nl*8
    movq    -40(%rsp), %rcx
    movq    %r15, %rdx
    imulq   %rax, %rdx
    leaq    (%rcx, %rdx, 8), %rdx

    # Scale D_i by beta
    leaq    (%rdx, %r15, 8), %rcx
.Lscale_d:
    cmpq    %rdx, %rcx
    jge     .Lscale_d_done
    movsd   (%rdx), %xmm0
    movsd   -16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    jmp     .Lscale_d
.Lscale_d_done:
    # Recompute D_i
    movq    -40(%rsp), %rcx
    movq    %r15, %rdx
    imulq   %rax, %rdx
    leaq    (%rcx, %rdx, 8), %rdx

    # j loop for accumulation
    xorl    %esi, %esi
.Lj2:
    cmpq    %r13, %rsi
    jge     .Lj2_done

    # t = tmp_i[j]
    leaq    (%r11, %rsi, 8), %rcx
    movsd   (%rcx), %xmm0

    # l loop
    xorl    %edi, %edi
.Ll:
    cmpq    %r15, %rdi
    jge     .Ll_done

    # &C[j][l] = C + (j*nl + l) * 8
    movq    -32(%rsp), %r8
    movq    %r15, %r9
    imulq   %rsi, %r9
    addq    %rdi, %r9
    leaq    (%r8, %r9, 8), %r9

    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1

    # &D_i[l] = D_i + l*8 = rdx + rdi*8
    leaq    (%rdx, %rdi, 8), %r9
    movsd   (%r9), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9)

    addq    $1, %rdi
    jmp     .Ll
.Ll_done:
    addq    $1, %rsi
    jmp     .Lj2
.Lj2_done:

    addq    $1, %rax
    jmp     .Louter

.Ldone:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
