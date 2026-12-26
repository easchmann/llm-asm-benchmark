.text
.globl trmm
.type trmm,@function

trmm:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A
    #   rcx = B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = m
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r10         # r10 = A
    movq    %rcx, %r11         # r11 = B

    vbroadcastsd %xmm0, %ymm1  # ymm1 = alpha broadcast (low lane = alpha)

    movq    %r9, %rbp
    andq    $-4, %rbp          # rbp = n4 = n - (n % 4)

    xorq    %r12, %r12         # i = 0

outer_i:
    cmpq    %r8, %r12
    jge     end_outer

    # rowB_i = B + i*n*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r14   # r14 = pointer to B row i

    leaq    1(%r12), %r13          # k = i + 1

inner_k:
    cmpq    %r8, %r13
    jge     k_done

    # coeff = A[k*m + i]
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    vbroadcastsd (%r10,%rax,8), %ymm2   # ymm2 = coeff broadcast

    # rowB_k = B + k*n*8
    movq    %r13, %rsi
    imulq   %r9, %rsi
    leaq    (%r11,%rsi,8), %r15        # r15 = pointer to B row k

    xorq    %rbx, %rbx
vec_j:
    cmpq    %rbp, %rbx
    jge     vec_j_done
    vmovupd (%r15,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r14,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    addq    $4, %rbx
    jmp     vec_j
vec_j_done:

    movq    %rbp, %rbx
rem_j:
    cmpq    %r9, %rbx
    jge     rem_j_done
    vmovsd  (%r15,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r14,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rbx,8)
    incq    %rbx
    jmp     rem_j
rem_j_done:

    incq    %r13
    jmp     inner_k

k_done:
    xorq    %rbx, %rbx
scale_vec:
    cmpq    %rbp, %rbx
    jge     scale_vec_done
    vmulpd  (%r14,%rbx,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    addq    $4, %rbx
    jmp     scale_vec
scale_vec_done:

    movq    %rbp, %rbx
scale_rem:
    cmpq    %r9, %rbx
    jge     scale_rem_done
    vmulsd  (%r14,%rbx,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r14,%rbx,8)
    incq    %rbx
    jmp     scale_rem
scale_rem_done:

    incq    %r12
    jmp     outer_i

end_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
