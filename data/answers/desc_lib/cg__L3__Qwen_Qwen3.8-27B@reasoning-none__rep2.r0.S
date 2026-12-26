.text
.globl cg

cg:
    push   %rbp
    mov    %rsp, %rbp
    sub    $128, %rsp

    mov    %rdi, -8(%rbp)
    mov    %rsi, -16(%rbp)
    mov    %rdx, -24(%rbp)
    mov    %rcx, -32(%rbp)
    mov    %r8,  -40(%rbp)
    mov    %r9,  -48(%rbp)
    mov    %r10, -56(%rbp)

    mov    -8(%rbp), %rax
    imul   -16(%rbp), %rax
    imul   -24(%rbp), %rax
    mov    %rax, -64(%rbp)

    mov    -64(%rbp), %rax
    shl    $3, %rax
    mov    -56(%rbp), %rbx
    lea    (%rbx,%rax), %rcx
    lea    (%rbx,%rax,2), %rdx
    mov    %rbx, -72(%rbp)
    mov    %rcx, -80(%rbp)
    mov    %rdx, -88(%rbp)

    mov    -40(%rbp), %r12
    mov    -48(%rbp), %r13
    mov    -72(%rbp), %r14
    mov    -80(%rbp), %r15
    mov    -88(%rbp), %rbx

    mov    -8(%rbp), %r8
    mov    -16(%rbp), %r9
    mov    -24(%rbp), %rcx
    mov    %r9, %rax
    imul   %rcx, %rax
    mov    %rax, -96(%rbp)

    # Compute Ax
    mov    $0, %rax
.ax_i:
    cmp    %r8, %rax
    jge    .ax_done
    mov    $0, %rdx
.ax_j:
    cmp    %r9, %rdx
    jge    .ax_ni
    mov    %rax, %r11
    imul   %r9, %r11
    add    %rdx, %r11
    imul   %rcx, %r11
    mov    $0, %r10
.ax_k:
    cmp    %rcx, %r10
    jge    .ax_nj
    lea    (%r11,%r10), %rsi
    lea    (%r13,%rsi,8), %r11
    movsd  (%r11), %xmm0
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    test   %rax, %rax
    jz     .ax_skip_im1
    mov    -96(%rbp), %rax
    sub    %rax, %rsi
    lea    (%r13,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    -96(%rbp), %rsi
.ax_skip_im1:
    cmp    %r8, %rax
    jl     .ax_skip_ip1
    jmp    .ax_skip_ip1
.ax_skip_ip1:
    test   %rdx, %rdx
    jz     .ax_skip_jm1
    sub    %rcx, %rsi
    lea    (%r13,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %rcx, %rsi
.ax_skip_jm1:
    cmp    %r9, %rdx
    jge    .ax_skip_jp1
    add    %rcx, %rsi
    lea    (%r13,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    sub    %rcx, %rsi
.ax_skip_jp1:
    test   %r10, %r10
    jz     .ax_skip_km1
    sub    $1, %rsi
    lea    (%r13,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    $1, %rsi
.ax_skip_km1:
    cmp    %rcx, %r10
    jge    .ax_skip_kp1
    add    $1, %rsi
    lea    (%r13,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    sub    $1, %rsi
.ax_skip_kp1:
    lea    (%r14,%rsi,8), %rax
    movsd  %xmm1, (%rax)
    inc    %r10
    jmp    .ax_k
.ax_nj:
    inc    %rdx
    jmp    .ax_j
.ax_ni:
    inc    %rax
    jmp    .ax_i
.ax_done:

    # r = b - Ax
    mov    -64(%rbp), %rax
    mov    $0, %rdx
.r_loop:
    cmp    %rax, %rdx
    jge    .r_done
    lea    (%r12,%rdx,8), %r11
    lea    (%r14,%rdx,8), %r10
    lea    (%r15,%rdx,8), %rbx
    movsd  (%r11), %xmm0
    movsd  (%r10), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, (%rbx)
    inc    %rdx
    jmp    .r_loop
.r_done:

    # p = r
    mov    -64(%rbp), %rax
    mov    $0, %rdx
.cp_loop:
    cmp    %rax, %rdx
    jge    .cp_done
    lea    (%r15,%rdx,8), %r11
    lea    (%rbx,%rdx,8), %r10
    movsd  (%r11), %xmm0
    movsd  %xmm0, (%r10)
    inc    %rdx
    jmp    .cp_loop
.cp_done:

    # Main CG loop
    mov    -32(%rbp), %rax  # iters
    test   %rax, %rax
    jz     .cg_skip

    # prev_r2 = dot(r,r)
    mov    -64(%rbp), %rax
    xor    %xmm0, %xmm0
    mov    $0, %rdx
.r2_loop:
    cmp    %rax, %rdx
    jge    .r2_done
    lea    (%r15,%rdx,8), %r11
    movsd  (%r11), %xmm1
    mulpd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rdx
    jmp    .r2_loop
.r2_done:
    movsd  %xmm0, -104(%rbp)  # prev_r2

    mov    -32(%rbp), %rax    # iters
    mov    $0, %rdx           # iter

.cg_iter:
    cmp    %rax, %rdx
    jge    .cg_done

    # Ap = A*p -> temp
    # Similar to Ax but using p (rbx) instead of x (r13)
    # And storing to temp (r14)
    mov    -8(%rbp), %r8
    mov    -16(%rbp), %r9
    mov    -24(%rbp), %rcx
    mov    $0, %rax
.ap_i:
    cmp    %r8, %rax
    jge    .ap_done
    mov    $0, %rdi
.ap_j:
    cmp    %r9, %rdi
    jge    .ap_ni
    mov    %rax, %r11
    imul   %r9, %r11
    add    %rdi, %r11
    imul   %rcx, %r11
    mov    $0, %r10
.ap_k:
    cmp    %rcx, %r10
    jge    .ap_nj
    lea    (%r11,%r10), %rsi
    lea    (%rbx,%rsi,8), %r11
    movsd  (%r11), %xmm0
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    test   %rax, %rax
    jz     .ap_skip_im1
    mov    -96(%rbp), %rax
    sub    %rax, %rsi
    lea    (%rbx,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    -96(%rbp), %rsi
.ap_skip_im1:
    test   %rdi, %rdi
    jz     .ap_skip_jm1
    sub    %rcx, %rsi
    lea    (%rbx,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %rcx, %rsi
.ap_skip_jm1:
    cmp    %r9, %rdi
    jge    .ap_skip_jp1
    add    %rcx, %rsi
    lea    (%rbx,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    sub    %rcx, %rsi
.ap_skip_jp1:
    test   %r10, %r10
    jz     .ap_skip_km1
    sub    $1, %rsi
    lea    (%rbx,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    $1, %rsi
.ap_skip_km1:
    cmp    %rcx, %r10
    jge    .ap_skip_kp1
    add    $1, %rsi
    lea    (%rbx,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    sub    $1, %rsi
.ap_skip_kp1:
    lea    (%r14,%rsi,8), %rax
    movsd  %xmm1, (%rax)
    inc    %r10
    jmp    .ap_k
.ap_nj:
    inc    %rdi
    jmp    .ap_j
.ap_ni:
    inc    %rax
    jmp    .ap_i
.ap_done:

    # alpha = r.r / p.Ap
    # Compute r.r
    mov    -64(%rbp), %rax
    xor    %xmm0, %xmm0
    mov    $0, %rdx
.rr_loop:
    cmp    %rax, %rdx
    jge    .rr_done
    lea    (%r15,%rdx,8), %r11
    movsd  (%r11), %xmm1
    mulpd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rdx
    jmp    .rr_loop
.rr_done:
    movsd  %xmm0, -112(%rbp)  # r2_new

    # Compute p.Ap
    xor    %xmm0, %xmm0
    mov    $0, %rdx
.pap_loop:
    cmp    %rax, %rdx
    jge    .pap_done
    lea    (%rbx,%rdx,8), %r11
    lea    (%r14,%rdx,8), %r10
    movsd  (%r11), %xmm1
    movsd  (%r10), %xmm2
    mulpd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %rdx
    jmp    .pap_loop
.pap_done:
    movsd  %xmm0, -120(%rbp)  # pAp

    # alpha = r2_new / pAp
    movsd  -112(%rbp), %xmm0
    movsd  -120(%rbp), %xmm1
    divsd  %xmm1, %xmm0
    movsd  %xmm0, -128(%rbp)  # alpha

    # x += alpha * p
    movsd  -128(%rbp), %xmm0
    mov    -64(%rbp), %rax
    mov    $0, %rdx
.xup_loop:
    cmp    %rax, %rdx
    jge    .xup_done
    lea    (%r13,%rdx,8), %r11
    lea    (%rbx,%rdx,8), %r10
    movsd  (%r11), %xmm1
    movsd  (%r10), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r11)
    inc    %rdx
    jmp    .xup_loop
.xup_done:

    # r -= alpha * Ap
    movsd  -128(%rbp), %xmm0
    mov    -64(%rbp), %rax
    mov    $0, %rdx
.rup_loop:
    cmp    %rax, %rdx
    jge    .rup_done
    lea    (%r15,%rdx,8), %r11
    lea    (%r14,%rdx,8), %r10
    movsd  (%r11), %xmm1
    movsd  (%r10), %xmm2
    mulsd  %xmm0, %xmm2
    subsd  %xmm2, %xmm1
    movsd  %xmm1, (%r11)
    inc    %rdx
    jmp    .rup_loop
.rup_done:

    # beta = r2_new / prev_r2
    movsd  -112(%rbp), %xmm0
    movsd  -104(%rbp), %xmm1
    divsd  %xmm1, %xmm0
    movsd  %xmm0, -104(%rbp)  # new prev_r2 = r2_new... wait
    # Actually beta = r2_new / prev_r2, and new prev_r2 = r2_new
    # So:
    movsd  -112(%rbp), %xmm0   # r2_new
    movsd  -104(%rbp), %xmm1   # prev_r2
    divsd  %xmm1, %xmm0         # beta
    movsd  %xmm0, -116(%rbp)   # beta
    movsd  -112(%rbp), -104(%rbp)  # prev_r2 = r2_new

    # p = r + beta * p
    movsd  -116(%rbp), %xmm0
    mov    -64(%rbp), %rax
    mov    $0, %rdx
.pup_loop:
    cmp    %rax, %rdx
    jge    .pup_done
    lea    (%r15,%rdx,8), %r11
    lea    (%rbx,%rdx,8), %r10
    movsd  (%r11), %xmm1       # r
    movsd  (%r10), %xmm2       # p
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r10)
    inc    %rdx
    jmp    .pup_loop
.pup_done:

    inc    %rdx
    jmp    .cg_iter
.cg_done:

    # Return r.r (final residual norm squared)
    mov    -64(%rbp), %rax
    xor    %xmm0, %xmm0
    mov    $0, %rdx
.frr_loop:
    cmp    %rax, %rdx
    jge    .frr_done
    lea    (%r15,%rdx,8), %r11
    movsd  (%r11), %xmm1
    mulpd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rdx
    jmp    .frr_loop
.frr_done:
    movsd  %xmm0, %xmm0

    mov    %rax, -64(%rbp)  # restore n? Not needed
    add    $128, %rsp
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %r8
    pop    %r9
    pop    %r10
    pop    %r11
    pop    %rbp
    ret

.cg_skip:
    # iters was 0, just compute r.r
    mov    -64(%rbp), %rax
    xor    %xmm0, %xmm0
    mov    $0, %rdx
.srr_loop:
    cmp    %rax, %rdx
    jge    .srr_done
    lea    (%r15,%rdx,8), %r11
    movsd  (%r11), %xmm1
    mulpd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rdx
    jmp    .srr_loop
.srr_done:
    add    $128, %rsp
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %r8
    pop    %r9
    pop    %r10
    pop    %r11
    pop    %rbp
    ret
