# mm2.S
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Integer args (SysV): ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9
# FP args: alpha=xmm0, beta=xmm1
# Stack args (at entry, before our prologue): [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # stack now: after 5 pushes + saved rbp = 6 pushes total -> rsp%16 == 0 is fine for 'call' alignment,
    # but we don't call anything so alignment doesn't matter here.

    mov     %rdi, %r12      # ni
    mov     %rsi, %r13      # nj
    mov     %rdx, %r14      # nk
    mov     %rcx, %r15      # nl

    # B, C, D are on the stack above the return address, which is above saved rbp.
    # At entry (right after 'push %rbp; mov %rsp,%rbp'): (%rbp+16)=B, (%rbp+24)=C, (%rbp+32)=D
    mov     16(%rbp), %r11   # B
    mov     24(%rbp), %rbx   # C  (temporarily; will move to stack slot)
    mov     32(%rbp), %rax   # D

    # Allocate scratch stack space for pointers + alpha/beta (keep 16-byte alignment)
    sub     $64, %rsp

    mov     %r9,  0(%rsp)    # A
    mov     %r11, 8(%rsp)    # B
    mov     %rbx, 16(%rsp)   # C
    mov     %rax, 24(%rsp)   # D
    mov     %r8,  32(%rsp)   # tmp
    movsd   %xmm0, 40(%rsp)  # alpha
    movsd   %xmm1, 48(%rsp)  # beta

    # ---------------------------------------------------------
    # Step 1: tmp = alpha * (A * B)   [ni x nj]
    # ---------------------------------------------------------
    mov     0(%rsp), %r10    # A
    mov     8(%rsp), %r9     # B
    mov     32(%rsp), %rbx   # tmp

    xor     %rcx, %rcx       # i = 0
.MM1_outer_i:
    cmp     %r12, %rcx
    jge     .MM1_done

    mov     %rcx, %rax
    imul    %r13, %rax           # i*nj
    lea     (%rbx,%rax,8), %r8   # tmp_row = tmp + i*nj

    # zero tmp_row
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rdx, %rdx
    mov     %r13, %rsi
    and     $-4, %rsi            # nj & ~3
.MM1_zero_vec:
    cmp     %rsi, %rdx
    jge     .MM1_zero_tail
    vmovupd %ymm0, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     .MM1_zero_vec
.MM1_zero_tail:
    cmp     %r13, %rdx
    jge     .MM1_zero_done
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rdx,8)
    inc     %rdx
    jmp     .MM1_zero_tail
.MM1_zero_done:

    xor     %rsi, %rsi           # k = 0
.MM1_k_loop:
    cmp     %r14, %rsi
    jge     .MM1_k_done

    # A_row[k] = A[i*nk + k]
    mov     %rcx, %rax
    imul    %r14, %rax
    add     %rsi, %rax
    vmovsd  (%r10,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%r9,%rax,8), %rdi    # B_row = B + k*nj

    xor     %rdx, %rdx            # j = 0
    mov     %r13, %r11
    and     $-4, %r11             # nj & ~3
.MM1_j_vec:
    cmp     %r11, %rdx
    jge     .MM1_j_tail
    vmovupd (%r8,%rdx,8), %ymm3
    vmovupd (%rdi,%rdx,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     .MM1_j_vec
.MM1_j_tail:
    cmp     %r13, %rdx
    jge     .MM1_j_done
    vmovsd  (%r8,%rdx,8), %xmm3
    vmovsd  (%rdi,%rdx,8), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm3
    vmovsd  %xmm3, (%r8,%rdx,8)
    inc     %rdx
    jmp     .MM1_j_tail
.MM1_j_done:

    inc     %rsi
    jmp     .MM1_k_loop
.MM1_k_done:

    # scale tmp_row by alpha
    vbroadcastsd 40(%rsp), %ymm5
    xor     %rdx, %rdx
    mov     %r13, %r11
    and     $-4, %r11
.MM1_scale_vec:
    cmp     %r11, %rdx
    jge     .MM1_scale_tail
    vmovupd (%r8,%rdx,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     .MM1_scale_vec
.MM1_scale_tail:
    cmp     %r13, %rdx
    jge     .MM1_scale_done
    vmovsd  (%r8,%rdx,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rdx,8)
    inc     %rdx
    jmp     .MM1_scale_tail
.MM1_scale_done:

    inc     %rcx
    jmp     .MM1_outer_i
.MM1_done:

    # ---------------------------------------------------------
    # Step 2: D = tmp * C + beta * D    [ni x nl]
    # ---------------------------------------------------------
    mov     16(%rsp), %r9    # C
    mov     24(%rsp), %rax   # D
    mov     32(%rsp), %rbx   # tmp

    xor     %rcx, %rcx       # i = 0
.MM2_outer_i:
    cmp     %r12, %rcx
    jge     .MM2_done

    mov     %rcx, %rdx
    imul    %r15, %rdx            # i*nl
    lea     (%rax,%rdx,8), %r8    # D_row = D + i*nl

    # D_row *= beta
    vbroadcastsd 48(%rsp), %ymm5
    xor     %rdx, %rdx
    mov     %r15, %rsi
    and     $-4, %rsi
.MM2_scale_vec:
    cmp     %rsi, %rdx
    jge     .MM2_scale_tail
    vmovupd (%r8,%rdx,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     .MM2_scale_vec
.MM2_scale_tail:
    cmp     %r15, %rdx
    jge     .MM2_scale_done
    vmovsd  (%r8,%rdx,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rdx,8)
    inc     %rdx
    jmp     .MM2_scale_tail
.MM2_scale_done:

    mov     %rcx, %rdx
    imul    %r13, %rdx            # i*nj
    lea     (%rbx,%rdx,8), %rdi   # tmp_row = tmp + i*nj

    xor     %rsi, %rsi            # j = 0
.MM2_j_loop:
    cmp     %r13, %rsi
    jge     .MM2_j_done

    vmovsd  (%rdi,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    mov     %rsi, %rdx
    imul    %r15, %rdx            # j*nl
    lea     (%r9,%rdx,8), %r11    # C_row = C + j*nl

    xor     %rdx, %rdx            # l = 0
    mov     %r15, %r10
    and     $-4, %r10
.MM2_l_vec:
    cmp     %r10, %rdx
    jge     .MM2_l_tail
    vmovupd (%r8,%rdx,8), %ymm3
    vmovupd (%r11,%rdx,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rdx,8)
    add     $4, %rdx
    jmp     .MM2_l_vec
.MM2_l_tail:
    cmp     %r15, %rdx
    jge     .MM2_l_done
    vmovsd  (%r8,%rdx,8), %xmm3
    vmovsd  (%r11,%rdx,8), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm3
    vmovsd  %xmm3, (%r8,%rdx,8)
    inc     %rdx
    jmp     .MM2_l_tail
.MM2_l_done:

    inc     %rsi
    jmp     .MM2_j_loop
.MM2_j_done:

    inc     %rcx
    jmp     .MM2_outer_i
.MM2_done:

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm2, .-mm2
