.globl atax
.text
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    push    %r12
    push    %r13

    # ---- zero y[0..n-1] ----
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
zero_loop:
    cmp     %rsi, %rax
    jge     zero_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     zero_loop
zero_done:

    xor     %r10, %r10        # i = 0
row_loop:
    cmp     %rdi, %r10
    jge     row_done

    # row base pointer: r11 = &A[i*n]
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rdx,%rax,8), %r11

    # n rounded down to multiple of 4
    mov     %rsi, %r13
    and     $-4, %r13

    # ---- dot product: tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r12, %r12
dot_vec_loop:
    cmp     %r13, %r12
    jge     dot_vec_done
    vmovupd (%r11,%r12,8), %ymm2
    vmovupd (%rcx,%r12,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %r12
    jmp     dot_vec_loop
dot_vec_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = vector partial sum

dot_scalar_loop:
    cmp     %rsi, %r12
    jge     dot_scalar_done
    movsd   (%r11,%r12,8), %xmm4
    movsd   (%rcx,%r12,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    inc     %r12
    jmp     dot_scalar_loop
dot_scalar_done:

    movsd   %xmm1, (%r9,%r10,8)   # tmp[i] = full sum (scalar in xmm1 low)

    # ---- update y[j] += A[i][j] * tmp[i] ----
    vbroadcastsd (%r9,%r10,8), %ymm6

    xor     %r12, %r12
update_vec_loop:
    cmp     %r13, %r12
    jge     update_vec_done
    vmovupd (%r11,%r12,8), %ymm2
    vmovupd (%r8,%r12,8), %ymm3
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%r12,8)
    add     $4, %r12
    jmp     update_vec_loop
update_vec_done:

update_scalar_loop:
    cmp     %rsi, %r12
    jge     update_scalar_done
    movsd   (%r11,%r12,8), %xmm4
    mulsd   %xmm1, %xmm4          # xmm1 still holds tmp[i] scalar
    movsd   (%r8,%r12,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%r12,8)
    inc     %r12
    jmp     update_scalar_loop
update_scalar_done:

    inc     %r10
    jmp     row_loop

row_done:
    vzeroupper
    pop     %r13
    pop     %r12
    ret
