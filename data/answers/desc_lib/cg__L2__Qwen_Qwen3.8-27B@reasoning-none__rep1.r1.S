.text
.globl cg
.p2align 4

cg:
    push   rbp
    mov    rbp, rsp
    sub    rsp, 48

    mov    r11, rdi
    mov    r12, rsi
    mov    r13, rdx
    mov    r14, r8
    mov    r15, r9
    mov    rax, rcx

    mov    rsi, r11
    imul   rsi, r12
    imul   rsi, r13
    mov    [rbp-8], rsi

    mov    rdx, rsi
    sal    rdx, 3
    lea    r8,  [r10+rdx]
    lea    rcx, [r10+rdx*2]
    mov    [rbp-16], r8
    mov    [rbp-24], rcx

    mov    rcx, rax
    mov    r8,  [rbp-24]
    call   _ax_kernel

    mov    rsi, r15
    mov    rdi, [rbp-24]
    mov    rax, [rbp-16]
    mov    rdx, [rbp-8]
    test   rdx, rdx
    je     .Lsub_done
    xor    r9, r9
.Lsub_loop:
    movsd  xmm0, [rsi+r9*8]
    movsd  xmm1, [rdi+r9*8]
    subsd  xmm0, xmm1
    movsd  [rax+r9*8], xmm0
    inc    r9
    cmp    r9, rdx
    jb     .Lsub_loop
.Lsub_done:

    mov    rsi, [rbp-16]
    mov    rdi, r10
    mov    rdx, [rbp-8]
    test   rdx, rdx
    je     .Lcopy_done
    xor    r9, r9
.Lcopy_loop:
    movsd  xmm0, [rsi+r9*8]
    movsd  [rdi+r9*8], xmm0
    inc    r9
    cmp    r9, rdx
    jb     .Lcopy_loop
.Lcopy_done:

    test   r14, r14
    je     .Lreturn

    mov    rsi, [rbp-16]
    mov    rdx, [rbp-8]
    xorpd  xmm0, xmm0
    test   rdx, rdx
    je     .Lr2_done
    xor    r9, r9
.Lr2_loop:
    movsd  xmm1, [rsi+r9*8]
    mulsd  xmm1, xmm1
    addsd  xmm0, xmm1
    inc    r9
    cmp    r9, rdx
    jb     .Lr2_loop
.Lr2_done:

.Lloop:
    test   r14, r14
    jle    .Lreturn

    mov    rcx, r10
    mov    r8,  [rbp-24]
    call   _ax_kernel

    mov    rsi, r10
    mov    rdi, [rbp-24]
    mov    rdx, [rbp-8]
    xorpd  xmm1, xmm1
    test   rdx, rdx
    je     .LpAp_done
    xor    r9, r9
.LpAp_loop:
    movsd  xmm2, [rsi+r9*8]
    movsd  xmm3, [rdi+r9*8]
    mulsd  xmm2, xmm3
    addsd  xmm1, xmm2
    inc    r9
    cmp    r9, rdx
    jb     .LpAp_loop
.LpAp_done:

    movsd  [rbp-32], xmm0
    divsd  xmm0, xmm1
    movsd  [rbp-40], xmm0

    mov    rsi, rax
    mov    rdi, r10
    mov    rdx, [rbp-8]
    movsd  xmm1, [rbp-40]
    test   rdx, rdx
    je     .Lxup_done
    xor    r9, r9
.Lxup_loop:
    movsd  xmm2, [rdi+r9*8]
    mulsd  xmm2, xmm1
    addsd  xmm2, [rsi+r9*8]
    movsd  [rsi+r9*8], xmm2
    inc    r9
    cmp    r9, rdx
    jb     .Lxup_loop
.Lxup_done:

    mov    rsi, [rbp-16]
    mov    rdi, [rbp-24]
    mov    rdx, [rbp-8]
    movsd  xmm1, [rbp-40]
    test   rdx, rdx
    je     .Lrup_done
    xor    r9, r9
.Lrup_loop:
    movsd  xmm2, [rdi+r9*8]
    mulsd  xmm2, xmm1
    subsd  xmm2, [rsi+r9*8]
    movsd  [rsi+r9*8], xmm2
    inc    r9
    cmp    r9, rdx
    jb     .Lrup_loop
.Lrup_done:

    mov    rsi, [rbp-16]
    mov    rdx, [rbp-8]
    xorpd  xmm0, xmm0
    test   rdx, rdx
    je     .Lr2n_done
    xor    r9, r9
.Lr2n_loop:
    movsd  xmm1, [rsi+r9*8]
    mulsd  xmm1, xmm1
    addsd  xmm0, xmm1
    inc    r9
    cmp    r9, rdx
    jb     .Lr2n_loop
.Lr2n_done:

    movsd  xmm1, [rbp-32]
    divsd  xmm0, xmm1
    movsd  [rbp-48], xmm0

    mov    rsi, r10
    mov    rdi, [rbp-16]
    mov    rdx, [rbp-8]
    movsd  xmm1, [rbp-48]
    test   rdx, rdx
    je     .Lpup_done
    xor    r9, r9
.Lpup_loop:
    movsd  xmm2, [rdi+r9*8]
    movsd  xmm3, [rsi+r9*8]
    mulsd  xmm3, xmm1
    addsd  xmm2, xmm3
    movsd  [rsi+r9*8], xmm2
    inc    r9
    cmp    r9, rdx
    jb     .Lpup_loop
.Lpup_done:

    movsd  [rbp-32], xmm0
    dec    r14
    jmp    .Lloop

.Lreturn:
    mov    rsi, [rbp-16]
    mov    rdx, [rbp-8]
    xorpd  xmm0, xmm0
    test   rdx, rdx
    je     .Lret_done
    xor    r9, r9
.Lret_loop:
    movsd  xmm1, [rsi+r9*8]
    mulsd  xmm1, xmm1
    addsd  xmm0, xmm1
    inc    r9
    cmp    r9, rdx
    jb     .Lret_loop
.Lret_done:
    leave
    ret

_ax_kernel:
    /* rcx=in, r8=out, r11=nx, r12=ny, r13=nz */
    xor    rsi, rsi
.Lax_i:
    cmp    rsi, r11
    jge    .Lax_done
    xor    rdi, rdi
.Lax_j:
    cmp    rdi, r12
    jge    .Lax_next_i
    xor    rdx, rdx
.Lax_k:
    cmp    rdx, r13
    jge    .Lax_next_j

    mov    r9, rsi
    imul   r9, r12
    add    r9, rdi
    imul   r9, r13
    add    r9, rdx

    movsd  xmm7, [rcx+r9*8]

    xorpd  xmm1, xmm1
    test   rsi, rsi
    je     .Lno_im1
    sub    r9, r13
    movsd  xmm1, [rcx+r9*8]
.Lno_im1:

    xorpd  xmm2, xmm2
    inc    rsi
    cmp    rsi, r11
    jge    .Lno_ip1
    add    r9, r13
    movsd  xmm2, [rcx+r9*8]
.Lno_ip1:
    dec    rsi

    xorpd  xmm3, xmm3
    test   rdi, rdi
    je     .Lno_jm1
    sub    r9, r13
    movsd  xmm3, [rcx+r9*8]
.Lno_jm1:

    xorpd  xmm4, xmm4
    inc    rdi
    cmp    rdi, r12
    jge    .Lno_jp1
    add    r9, r13
    movsd  xmm4, [rcx+r9*8]
.Lno_jp1:
    dec    rdi

    xorpd  xmm5, xmm5
    test   rdx, rdx
    je     .Lno_km1
    sub    r9, 1
    movsd  xmm5, [rcx+r9*8]
.Lno_km1:

    xorpd  xmm6, xmm6
    inc    rdx
    cmp    rdx, r13
    jge    .Lno_kp1
    add    r9, 1
    movsd  xmm6, [rcx+r9*8]
.Lno_kp1:
    dec    rdx

    mov    r9, rsi
    imul   r9, r12
    add    r9, rdi
    imul   r9, r13
    add    r9, rdx

    movsd  xmm0, [rcx+r9*8]
    addsd  xmm0, xmm0
    addsd  xmm0, xmm0
    addsd  xmm0, xmm0
    addsd  xmm0, xmm0
    addsd  xmm0, xmm0
    subsd  xmm0, xmm1
    subsd  xmm0, xmm2
    subsd  xmm0, xmm3
    subsd  xmm0, xmm4
    subsd  xmm0, xmm5
    subsd  xmm0, xmm6
    movsd  [r8+r9*8], xmm0

    inc    rdx
    jmp    .Lax_k
.Lax_next_j:
    inc    rdi
    jmp    .Lax_j
.Lax_next_i:
    inc    rsi
    jmp    .Lax_i
.Lax_done:
    ret
