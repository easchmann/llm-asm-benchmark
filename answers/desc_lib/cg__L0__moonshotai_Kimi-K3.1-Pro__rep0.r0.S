.text
.globl cg
.type cg, @function
.p2align 4
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    # Save arguments and dimensions.
    movq    %rdi, %r12              # nx
    movq    %rsi, %r13              # ny
    movq    %rdx, %r14              # nz
    movq    %rcx, %r15              # remaining iterations
    movq    %r8,  %rbx              # b
    movq    %r9,  -88(%rbp)         # x

    # plane = ny*nz, n = nx*ny*nz.
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -56(%rbp)         # plane
    imulq   %r12, %rax
    movq    %rax, -48(%rbp)         # n

    # r = work, p = work+n, q = work+2*n.
    movq    16(%rbp), %rax
    movq    %rax, -64(%rbp)
    movq    -48(%rbp), %rcx
    leaq    (%rax,%rcx,8), %rdx
    movq    %rdx, -72(%rbp)
    leaq    (%rdx,%rcx,8), %rdx
    movq    %rdx, -80(%rbp)

    # apply(nx, ny, nz, x, q)
    movq    -88(%rbp), %r8          # u = x
    movq    -80(%rbp), %r9          # v = q
    xorl    %r10d, %r10d            # i
.La0_i:
    cmpq    %r12, %r10
    jge     .La0_done
    xorl    %r11d, %r11d            # j
.La0_j:
    cmpq    %r13, %r11
    jge     .La0_next_i
    xorl    %edi, %edi              # k
.La0_k:
    cmpq    %r14, %rdi
    jge     .La0_next_j

    # c = (i*ny + j)*nz + k
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax

    movsd   (%r8,%rax,8), %xmm0
    mulsd   .LC_six(%rip), %xmm0

    testq   %r10, %r10
    jz      .La0_no_im
    movq    %rax, %rcx
    subq    -56(%rbp), %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_im:
    leaq    1(%r10), %rdx
    cmpq    %r12, %rdx
    jge     .La0_no_ip
    movq    %rax, %rcx
    addq    -56(%rbp), %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_ip:
    testq   %r11, %r11
    jz      .La0_no_jm
    movq    %rax, %rcx
    subq    %r14, %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_jm:
    leaq    1(%r11), %rdx
    cmpq    %r13, %rdx
    jge     .La0_no_jp
    movq    %rax, %rcx
    addq    %r14, %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_jp:
    testq   %rdi, %rdi
    jz      .La0_no_km
    movq    %rax, %rcx
    decq    %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_km:
    leaq    1(%rdi), %rdx
    cmpq    %r14, %rdx
    jge     .La0_no_kp
    movq    %rax, %rcx
    incq    %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La0_no_kp:
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rdi
    jmp     .La0_k
.La0_next_j:
    incq    %r11
    jmp     .La0_j
.La0_next_i:
    incq    %r10
    jmp     .La0_i
.La0_done:

    # r[i] = b[i] - q[i]; p[i] = r[i].
    movq    -64(%rbp), %r8
    movq    -72(%rbp), %r9
    movq    -80(%rbp), %r10
    xorl    %eax, %eax
.Linit_rp:
    cmpq    -48(%rbp), %rax
    jge     .Linit_rp_done
    movsd   (%rbx,%rax,8), %xmm0
    subsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Linit_rp
.Linit_rp_done:

    # rr = dot(n, r, r)
    pxor    %xmm0, %xmm0
    movq    -64(%rbp), %r8
    xorl    %eax, %eax
.Ldot_rr:
    cmpq    -48(%rbp), %rax
    jge     .Ldot_rr_done
    movsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot_rr
.Ldot_rr_done:
    movsd   %xmm0, -96(%rbp)

    testq   %r15, %r15
    jz      .Lcg_done

.Lcg_iter:
    # apply(nx, ny, nz, p, q)
    movq    -72(%rbp), %r8          # u = p
    movq    -80(%rbp), %r9          # v = q
    xorl    %r10d, %r10d
.La1_i:
    cmpq    %r12, %r10
    jge     .La1_done
    xorl    %r11d, %r11d
.La1_j:
    cmpq    %r13, %r11
    jge     .La1_next_i
    xorl    %edi, %edi
.La1_k:
    cmpq    %r14, %rdi
    jge     .La1_next_j

    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax

    movsd   (%r8,%rax,8), %xmm0
    mulsd   .LC_six(%rip), %xmm0

    testq   %r10, %r10
    jz      .La1_no_im
    movq    %rax, %rcx
    subq    -56(%rbp), %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_im:
    leaq    1(%r10), %rdx
    cmpq    %r12, %rdx
    jge     .La1_no_ip
    movq    %rax, %rcx
    addq    -56(%rbp), %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_ip:
    testq   %r11, %r11
    jz      .La1_no_jm
    movq    %rax, %rcx
    subq    %r14, %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_jm:
    leaq    1(%r11), %rdx
    cmpq    %r13, %rdx
    jge     .La1_no_jp
    movq    %rax, %rcx
    addq    %r14, %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_jp:
    testq   %rdi, %rdi
    jz      .La1_no_km
    movq    %rax, %rcx
    decq    %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_km:
    leaq    1(%rdi), %rdx
    cmpq    %r14, %rdx
    jge     .La1_no_kp
    movq    %rax, %rcx
    incq    %rcx
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.La1_no_kp:
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rdi
    jmp     .La1_k
.La1_next_j:
    incq    %r11
    jmp     .La1_j
.La1_next_i:
    incq    %r10
    jmp     .La1_i
.La1_done:

    # denominator = dot(n, p, q)
    pxor    %xmm0, %xmm0
    movq    -72(%rbp), %r8
    movq    -80(%rbp), %r9
    xorl    %eax, %eax
.Ldot_pq:
    cmpq    -48(%rbp), %rax
    jge     .Ldot_pq_done
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot_pq
.Ldot_pq_done:

    # alpha = rr / denominator
    movsd   -96(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -104(%rbp)

    # x[i] += alpha*p[i]; r[i] -= alpha*q[i].
    movq    -88(%rbp), %r8
    movq    -64(%rbp), %r9
    movq    -72(%rbp), %r10
    movq    -80(%rbp), %r11
    movsd   -104(%rbp), %xmm0
    xorl    %eax, %eax
.Lupdate_xr:
    cmpq    -48(%rbp), %rax
    jge     .Lupdate_xr_done

    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r10,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rax,8)

    movsd   (%r9,%rax,8), %xmm1
    movsd   (%r11,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%rax,8)

    incq    %rax
    jmp     .Lupdate_xr
.Lupdate_xr_done:

    # rr_new = dot(n, r, r)
    pxor    %xmm0, %xmm0
    movq    -64(%rbp), %r8
    xorl    %eax, %eax
.Ldot_rr_new:
    cmpq    -48(%rbp), %rax
    jge     .Ldot_rr_new_done
    movsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot_rr_new
.Ldot_rr_new_done:

    # beta = rr_new/rr; rr = rr_new.
    movsd   -96(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm0            # xmm0 = beta
    movsd   %xmm2, -96(%rbp)

    # p[i] = r[i] + beta*p[i].
    movq    -64(%rbp), %r8
    movq    -72(%rbp), %r9
    xorl    %eax, %eax
.Lupdate_p:
    cmpq    -48(%rbp), %rax
    jge     .Lupdate_p_done
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%rax,8)
    incq    %rax
    jmp     .Lupdate_p
.Lupdate_p_done:

    decq    %r15
    jnz     .Lcg_iter

.Lcg_done:
    movsd   -96(%rbp), %xmm0
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size cg, .-cg

.section .rodata
.p2align 3
.LC_six:
    .double 6.0

.section .note.GNU-stack,"",@progbits
