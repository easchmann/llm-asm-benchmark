    .text
    .globl trmm
    .p2align 4
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm5          # ymm5 = alpha broadcast to 4 lanes

    mov     %rdi, %r12
    shl     $3, %r12                   # r12 = m*8  (A row stride in bytes)

    mov     %rsi, %r13
    shl     $3, %r13                   # r13 = n*8  (B row stride in bytes)

    mov     %rsi, %r15
    and     $-4, %r15                  # r15 = n & ~3  (elements handled by vector loop)
    shl     $3, %r15                   # r15 = bytes handled by vector loop

    xor     %r8, %r8                   # i = 0
    mov     %rcx, %r10                 # row_i_ptr = B + i*row_bytes  (i=0)

outer_loop:
    cmp     %rdi, %r8
    jge     outer_done

    lea     1(%r8), %r9                # k = i + 1

    lea     (%r10,%r13), %r11          # row_k_ptr = row_i_ptr + row_bytes (k = i+1)

    mov     %r9, %rax
    imul    %r12, %rax                 # rax = k * arow_bytes
    add     %rdx, %rax                 # rax = A + k*arow_bytes
    lea     (%rax,%r8,8), %r14         # A_ik_ptr = A + k*arow_bytes + i*8

inner_loop:
    cmp     %rdi, %r9
    jge     inner_done

    vbroadcastsd (%r14), %ymm1         # ymm1 = A[k,i] broadcast

    xor     %rax, %rax                 # j (byte offset) = 0
vec_loop:
    cmp     %r15, %rax
    jge     vec_done
    vmovupd (%r10,%rax), %ymm2         # B[i, j..j+3]
    vmovupd (%r11,%rax), %ymm3         # B[k, j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4        # ymm4 = a * B[k,j..]
    vaddpd  %ymm2, %ymm4, %ymm2        # ymm2 = B[i,j..] + ymm4
    vmovupd %ymm2, (%r10,%rax)
    add     $32, %rax
    jmp     vec_loop
vec_done:

tail_loop:
    cmp     %r13, %rax
    jge     tail_done
    vmovsd  (%r10,%rax), %xmm2
    vmovsd  (%r11,%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  %xmm2, (%r10,%rax)
    add     $8, %rax
    jmp     tail_loop
tail_done:

    inc     %r9
    add     %r13, %r11
    add     %r12, %r14
    jmp     inner_loop

inner_done:
    xor     %rax, %rax
scale_vec_loop:
    cmp     %r15, %rax
    jge     scale_vec_done
    vmovupd (%r10,%rax), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax)
    add     $32, %rax
    jmp     scale_vec_loop
scale_vec_done:

scale_tail_loop:
    cmp     %r13, %rax
    jge     scale_tail_done
    vmovsd  (%r10,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax)
    add     $8, %rax
    jmp     scale_tail_loop
scale_tail_done:

    inc     %r8
    add     %r13, %r10
    jmp     outer_loop

outer_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
