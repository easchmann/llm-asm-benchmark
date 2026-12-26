    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r8 = n8 = n*8
    movq    %rsi, %r8
    shlq    $3, %r8

    # r9 = m8 = m*8
    movq    %rdi, %r9
    shlq    $3, %r9

    # r12 = B_end = B + m*n*8
    movq    %rdi, %rax
    imulq   %r8, %rax
    leaq    (%rcx,%rax), %r12

    # r10 = bi_ptr = B (row i pointer, starts at row 0)
    movq    %rcx, %r10

    # r11 = a_start = A + m8  (address of A[1*m + 0])
    leaq    (%rdx,%r9), %r11

    # ymm1 = broadcast(alpha)
    vbroadcastsd %xmm0, %ymm1

outer_loop:
    cmpq    %r12, %r10
    jge     outer_done

    # bk_ptr = bi_ptr + n8  (row i+1)
    leaq    (%r10,%r8), %r13
    # ak_ptr = a_start
    movq    %r11, %r14

inner_loop_k:
    cmpq    %r12, %r13
    jge     inner_done

    vmovsd       (%r14), %xmm2        # scalar a = A[k*m+i]
    vbroadcastsd %xmm2, %ymm3         # vector broadcast of a

    xorq    %r15, %r15                # j = 0

vec_j_loop:
    leaq    4(%r15), %rax
    cmpq    %rsi, %rax
    jg      vec_j_done

    vmovupd (%r13,%r15,8), %ymm4      # B[k, j:j+4)
    vmulpd  %ymm3, %ymm4, %ymm4       # *= a
    vmovupd (%r10,%r15,8), %ymm5      # B[i, j:j+4)
    vaddpd  %ymm4, %ymm5, %ymm5       # += product
    vmovupd %ymm5, (%r10,%r15,8)      # store back

    addq    $4, %r15
    jmp     vec_j_loop
vec_j_done:

tail_j_loop:
    cmpq    %rsi, %r15
    jge     tail_j_done

    vmovsd  (%r13,%r15,8), %xmm4      # B[k,j]
    vmulsd  %xmm2, %xmm4, %xmm4       # *= a
    vmovsd  (%r10,%r15,8), %xmm5      # B[i,j]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r15,8)

    incq    %r15
    jmp     tail_j_loop
tail_j_done:

    addq    %r8, %r13                 # bk_ptr += n8
    addq    %r9, %r14                 # ak_ptr += m8
    jmp     inner_loop_k

inner_done:
    # scale row i by alpha
    xorq    %r15, %r15

scale_vec_loop:
    leaq    4(%r15), %rax
    cmpq    %rsi, %rax
    jg      scale_vec_done

    vmovupd (%r10,%r15,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%r15,8)

    addq    $4, %r15
    jmp     scale_vec_loop
scale_vec_done:

scale_tail_loop:
    cmpq    %rsi, %r15
    jge     scale_tail_done

    vmovsd  (%r10,%r15,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r15,8)

    incq    %r15
    jmp     scale_tail_loop
scale_tail_done:

    addq    %r8, %r10                 # bi_ptr += n8
    addq    %r9, %r11                 # a_start += m8
    addq    $8, %r11                  # a_start += 8  (total += m8+8)
    jmp     outer_loop

outer_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size trmm, .-trmm
