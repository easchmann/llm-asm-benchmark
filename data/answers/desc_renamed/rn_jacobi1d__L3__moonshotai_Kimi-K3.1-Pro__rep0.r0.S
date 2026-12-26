        .text
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        # rdi = w, rsi = reps, rdx = u, rcx = len
        # Interior indices are 1 through len-2.
        leaq    -2(%rcx), %r9          # last interior index
        leaq    -5(%rcx), %r10         # last index allowing a 4-element vector
        vmovapd .Lthree(%rip), %ymm1

.Lsweep:
        # First pass: w[i] = (u[i-1] + u[i] + u[i+1]) / 3.
        movq    $1, %rax
        cmpq    %r10, %rax
        jg      .Lw_scalar_entry

.Lw_vector:
        vmovupd -8(%rdx,%rax,8), %ymm0
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jle     .Lw_vector

.Lw_scalar_entry:
        cmpq    %r9, %rax
        jg      .Lw_done

.Lw_scalar:
        vmovsd  -8(%rdx,%rax,8), %xmm0
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r9, %rax
        jle     .Lw_scalar

.Lw_done:
        # Second pass: u[i] = (w[i-1] + w[i] + w[i+1]) / 3.
        movq    $1, %rax
        cmpq    %r10, %rax
        jg      .Lu_scalar_entry

.Lu_vector:
        vmovupd -8(%rdi,%rax,8), %ymm0
        vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rdi,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jle     .Lu_vector

.Lu_scalar_entry:
        cmpq    %r9, %rax
        jg      .Lu_done

.Lu_scalar:
        vmovsd  -8(%rdi,%rax,8), %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdi,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        cmpq    %r9, %rax
        jle     .Lu_scalar

.Lu_done:
        decq    %rsi
        jne     .Lsweep

        vzeroupper
        ret
        .size   avg3_sweeps, .-avg3_sweeps

        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
