    .text
    .globl atax
    .type  atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r12
    and     $-4, %r12              # r12 = n rounded down to a multiple of 4

    # ---- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j] ----
    xor     %ebx, %ebx             # i = 0
    mov     %rdx, %r10             # r10 = pointer to row i
.L1_row:
    cmp     %rdi, %rbx
    jge     .L1_done
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax             # j = 0
.L1_vec:
    cmp     %r12, %rax
    jge     .L1_vec_done
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .L1_vec
.L1_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 low = horizontal sum
.L1_tail:
    cmp     %rsi, %rax
    jge     .L1_tail_done
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .L1_tail
.L1_tail_done:
    vmovsd  %xmm0, (%r9,%rbx,8)    # tmp[i] = dot
    lea     (%r10,%rsi,8), %r10    # next row
    inc     %rbx
    jmp     .L1_row
.L1_done:

    # ---- Phase 2: y[j] = 0 for all j ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.L2_vec:
    cmp     %r12, %rax
    jge     .L2_vec_done
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .L2_vec
.L2_vec_done:
.L2_tail:
    cmp     %rsi, %rax
    jge     .L2_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .L2_tail
.L2_done:

    # ---- Phase 3: y[j] += tmp[i] * A[i*n+j] for each row i ----
    xor     %ebx, %ebx             # i = 0
    mov     %rdx, %r10             # r10 = pointer to row i
.L3_row:
    cmp     %rdi, %rbx
    jge     .L3_done
    vbroadcastsd (%r9,%rbx,8), %ymm2   # ymm2 = tmp[i] in all lanes
    xor     %eax, %eax
.L3_vec:
    cmp     %r12, %rax
    jge     .L3_vec_done
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    add     $4, %rax
    jmp     .L3_vec
.L3_vec_done:
.L3_tail:
    cmp     %rsi, %rax
    jge     .L3_tail_done
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1    # xmm2 low lane = tmp[i]
    vmovsd  (%r8,%rax,8), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    inc     %rax
    jmp     .L3_tail
.L3_tail_done:
    lea     (%r10,%rsi,8), %r10
    inc     %rbx
    jmp     .L3_row
.L3_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
