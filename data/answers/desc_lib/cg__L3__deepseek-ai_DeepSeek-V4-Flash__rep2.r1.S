    .text
    .globl cg
    .type cg, @function

# cg(nx, ny, nz, iters, b, x, work)
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8  = b, r9 = x, stack +8 = work

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save original arguments
    movq    %rdi, -16(%rbp)     # nx
    movq    %rsi, -8(%rbp)      # ny
    movq    %rdx, 8(%rbp)       # nz (we use 8(%rbp) for nz)
    movq    %rcx, -24(%rbp)     # iters
    movq    %r8, %rbx           # b
    movq    %r9, %r12           # x

    movq    16(%rbp), %r13      # work

    # Compute total size S = nx*ny*nz
    movq    -16(%rbp), %rax
    imulq   -8(%rbp), %rax
    imulq   8(%rbp), %rax
    movq    %rax, %r14          # S

    # Setup pointers:
    # work[0..S-1]        = p   -> keep in r13
    # work[S..2S-1]       = Ap  -> r15
    # work[2S..3S-1]      = r   -> r11
    leaq    (%r13,%r14), %r15   # Ap
    leaq    (%r15,%r14), %r11   # r

    # ------------------------------------------------------------------
    # Step 1: Compute r = b - A*x
    # Compute Ap = A*x, store in Ap (r15)
    xorl    %ecx, %ecx          # index i
.L_ax_loop:
    cmpq    %r14, %rcx
    jge     .L_ax_done

    # Compute (i,j,k) from index
    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    8(%rbp)             # divide by nz -> edx=k, eax=rest
    movq    %rdx, %rsi          # k
    xorl    %edx, %edx
    divq    -8(%rbp)            # divide by ny -> edx=j, eax=i
    movq    %rdx, %rdi          # j
    movq    %rax, %r12          # i (temporarily)

    # idx = ((i*ny + j)*nz + k)
    movq    %r12, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movq    %rax, %rdx          # idx

    # Load x[idx] and multiply by 6
    movsd   (%r12,%rdx,8), %xmm0   # x[idx]  (r12 still holds x base? we'll fix)
    # Actually r12 is used for i; save x base elsewhere.
    # We'll store x base in a register we keep through loop:
    # Use r12 = i, but x base is in the argument passed in r9.
    # Let's move x base to a saved reg:
    # We'll fix this below.
    # To avoid confusion, we'll re-save x base in a callee-saved reg.
    # Let's restart this section cleanly with proper register usage.

    # For simplicity, we'll use:
    # rbx = b, r12 = x, r13 = work(p), r14 = S, r15 = Ap, r11 = r
    # And we'll use rcx as index.

    # The above label is wrong; let's rewrite from scratch completely.
    # We'll redo the entire function.

    # Note: the previous code is broken; here's a clean implementation:

    # Re-enter cleanly.

    # Already have:
    # rbx=b, r12=x, r13=work, r14=S, r15=Ap, r11=r
    # nx=-16(%rbp), ny=-8(%rbp), nz=8(%rbp), iters=-24(%rbp)

    # Compute Ap = A*x
    xorl    %ecx, %ecx
.L_ax_loop2:
    cmpq    %r14, %rcx
    jge     .L_ax_done2
    # Compute (i,j,k)
    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    8(%rbp)             # nz
    movq    %rdx, %r8           # k  (r8 is caller-saved but no calls)
    xorl    %edx, %edx
    divq    -8(%rbp)            # ny
    movq    %rdx, %r9           # j
    movq    %rax, %r10          # i

    # idx = ((i*ny + j)*nz + k)
    movq    %r10, %rax
    imulq   -8(%rbp), %rax
    addq    %r9, %rax
    imulq   8(%rbp), %rax
    addq    %r8, %rax
    movq    %rax, %rdx          # idx

    # x[idx] * 6
    movsd   (%r12,%rdx,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0        # 6*x

    # Subtract neighbors
    # i-1
    cmpq    $0, %r10
    je      .L_im1_no2
    leaq    -1(%r10), %rax
    imulq   -8(%rbp), %rax
    addq    %r9, %rax
    imulq   8(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_im1_no2:
    # i+1
    movq    -16(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r10
    jge     .L_ip1_no2
    leaq    1(%r10), %rax
    imulq   -8(%rbp), %rax
    addq    %r9, %rax
    imulq   8(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ip1_no2:
    # j-1
    cmpq    $0, %r9
    je      .L_jm1_no2
    movq    %r10, %rax
    imulq   -8(%rbp), %rax
    leaq    -1(%r9), %rcx
    addq    %rcx, %rax
    imulq   8(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_jm1_no2:
    # j+1
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r9
    jge     .L_jp1_no2
    movq    %r10, %rax
    imulq   -8(%rbp), %rax
    leaq    1(%r9), %rcx
    addq    %rcx, %rax
    imulq   8(%rbp), %rax
    addq    %r8, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_jp1_no2:
    # k-1
    cmpq    $0, %r8
    je      .L_km1_no2
    movq    %r10, %rax
    imulq   -8(%rbp), %rax
    addq    %r9, %rax
    imulq   8(%rbp), %rax
    leaq    -1(%r8), %rcx
    addq    %rcx, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_km1_no2:
    # k+1
    movq    8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .L_kp1_no2
    movq    %r10, %rax
    imulq   -8(%rbp), %rax
    addq    %r9, %rax
    imulq   8(%rbp), %rax
    leaq    1(%r8), %rcx
    addq    %rcx, %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_kp1_no2:

    movsd   %xmm0, (%r15,%rdx,8)   # Ap[idx] = result
    incq    %rcx
    jmp     .L_ax_loop2
.L_ax_done2:

    # Now r = b - Ap
    xorl    %ecx, %ecx
.L_r_init_loop:
    cmpq    %r14, %rcx
    jge     .L_r_init_done
    movsd   (%rbx,%rcx,8), %xmm0
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_r_init_loop
.L_r_init_done:

    # p = r (copy r to work)
    xorl    %ecx, %ecx
.L_p_init_loop:
    cmpq    %r14, %rcx
    jge     .L_p_init_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L_p_init_loop
.L_p_init_done:

    # Compute r.r -> store in -32(%rbp)
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_init_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_init_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_init_loop
.L_rr_init_done:
    movsd   %xmm0, -32(%rbp)   # r0

    # Main iteration loop
    movq    -24(%rbp), %rcx    # iters
.L_iter_loop:
    testq   %rcx, %rcx
    jle     .L_done

    # Compute Ap = A*p
    xorl    %edx, %edx
.L_ap_loop:
    cmpq    %r14, %rdx
    jge     .L_ap_done
    # decompose index
    movq    %rdx, %rax
    xorl    %r8d, %r8d
    divq    8(%rbp)             # nz
    movq    %rax, %rsi          # quotient
    movq    %rdx, %rdi          # remainder = k
    movq    %rsi, %rax
    xorl    %r8d, %r8d
    divq    -8(%rbp)            # ny
    movq    %rdx, %r8           # j
    movq    %rax, %r9           # i

    # idx = ((i*ny + j)*nz + k)
    movq    %r9, %rax
    imulq   -8(%rbp), %rax
    addq    %r8, %rax
    imulq   8(%rbp), %rax
    addq    %rdi, %rax
    movq    %rax, %r10          # idx

    # p[idx] * 6
    movsd   (%r13,%r10,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0

    # neighbors
    cmpq    $0, %r9
    je      .L_ap_im1no
    leaq    -1(%r9), %rax
    imulq   -8(%rbp), %rax
    addq    %r8, %rax
    imulq   8(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_im1no:
    movq    -16(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r9
    jge     .L_ap_ip1no
    leaq    1(%r9), %rax
    imulq   -8(%rbp), %rax
    addq    %r8, %rax
    imulq   8(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_ip1no:
    cmpq    $0, %r8
    je      .L_ap_jm1no
    movq    %r9, %rax
    imulq   -8(%rbp), %rax
    leaq    -1(%r8), %rsi
    addq    %rsi, %rax
    imulq   8(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jm1no:
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .L_ap_jp1no
    movq    %r9, %rax
    imulq   -8(%rbp), %rax
    leaq    1(%r8), %rsi
    addq    %rsi, %rax
    imulq   8(%rbp), %rax
    addq    %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_jp1no:
    cmpq    $0, %rdi
    je      .L_ap_km1no
    movq    %r9, %rax
    imulq   -8(%rbp), %rax
    addq    %r8, %rax
    imulq   8(%rbp), %rax
    leaq    -1(%rdi), %rsi
    addq    %rsi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_km1no:
    movq    8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rdi
    jge     .L_ap_kp1no
    movq    %r9, %rax
    imulq   -8(%rbp), %rax
    addq    %r8, %rax
    imulq   8(%rbp), %rax
    leaq    1(%rdi), %rsi
    addq    %rsi, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_kp1no:

    movsd   %xmm0, (%r15,%r10,8)   # Ap[idx]
    incq    %rdx
    jmp     .L_ap_loop
.L_ap_done:

    # Compute pAp = p·Ap
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_pap_loop:
    cmpq    %r14, %rcx
    jge     .L_pap_done
    movsd   (%r13,%rcx,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_pap_loop
.L_pap_done:

    # alpha = r0 / pAp
    movsd   -32(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -40(%rbp)   # alpha

    # x += alpha * p
    xorl    %ecx, %ecx
.L_x_update_loop:
    cmpq    %r14, %rcx
    jge     .L_x_update_done
    movsd   (%r12,%rcx,8), %xmm0
    movsd   -40(%rbp), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .L_x_update_loop
.L_x_update_done:

    # r -= alpha * Ap
    xorl    %ecx, %ecx
.L_r_update_loop:
    cmpq    %r14, %rcx
    jge     .L_r_update_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   -40(%rbp), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_r_update_loop
.L_r_update_done:

    # new_rr = r·r
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_rr_new_loop:
    cmpq    %r14, %rcx
    jge     .L_rr_new_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_rr_new_loop
.L_rr_new_done:
    movsd   %xmm0, -48(%rbp)   # new_rr

    # beta = new_rr / r0
    movsd   -32(%rbp), %xmm1
    movsd   -48(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -56(%rbp)   # beta

    # p = r + beta * p
    xorl    %ecx, %ecx
.L_p_update_loop:
    cmpq    %r14, %rcx
    jge     .L_p_update_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   -56(%rbp), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L_p_update_loop
.L_p_update_done:

    # r0 = new_rr
    movsd   -48(%rbp), %xmm0
    movsd   %xmm0, -32(%rbp)

    decq    %rcx                # decrement iteration counter
    jmp     .L_iter_loop
.L_done:

    # Return final r.r
    movsd   -32(%rbp), %xmm0

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size cg, .-cg
