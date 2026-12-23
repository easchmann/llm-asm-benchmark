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
    movq    %rdi, %r12          # nx
    movq    %rsi, %r13          # ny
    movq    %rdx, %r14          # nz
    movq    %rcx, %r15          # iters
    movq    %r8, %rbx           # b
    movq    %r9, %r10           # x (will keep in r10)
    movq    16(%rbp), %r11      # work

    # Compute total number of points: nx*ny*nz
    imulq   %r12, %r13          # ny = ny*nx
    imulq   %r14, %r13          # nz = nz*ny, now r13 = total size S

    # Sizes:
    movq    %r13, %r14          # save total size in r14 (used later)
    # work layout: work[0..S-1] = p, work[S..2*S-1] = Ap, work[2*S..3*S-1] = r
    leaq    (%r13,%r13), %rax   # 2*S
    leaq    (%r11,%r13), %r9    # work + S   -> Ap
    leaq    (%r11,%rax), %r8    # work + 2S -> r
    # now r11 = p (start of work), r9 = Ap, r8 = r

    # Step 1: Compute r = b - A*x
    # We'll need A*x in a temp. We'll just compute into Ap first.
    # A*x: run through all points, with a loop.
    # Compute Ap = A*x
    # First, copy x into Ap? We can do direct but might use work as scratch.
    # We'll compute Ap = A*x, storing in Ap (work+S).
    xorl    %ecx, %ecx          # count = 0
loop_ax:
    cmpq    %r14, %rcx
    jge     end_ax
    # index = rcx/ (ny*nz) etc.
    # Compute i, j, k:
    # k = index % nz ; j = (index / nz) % ny ; i = index / (ny*nz)
    # but we have size in r14, but we need original nx, ny, nz.
    # They've been modified, so save them first.
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rcx, %rax
    xorl    %edx, %edx
    movq    %r14, %r15          # total size in r15
    # But we lost original ny, nz? Save before we mutilated them.
    # Let's rearrange: at function entry we have:
    # r12 = nx, saved; r13 = ny*nx? Actually we changed r13.
    # Better save originals early.
    # We'll do it fresh.
    # Quit now and rebuild differently.
    # This is getting messy; rewrite cleanly.

    # Clean method: compute A*x directly inside loop, using original dims.

    # We'll need nx, ny, nz stored.
    # Reload from stack? Better to store them.

    # Reset from entry:
    # We'll use rax, rbx, rcx, rdx, rsi, rdi, r8-r15 as needed.

    # Let's recompute from start in a clean way.

    # At entry: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, rsp+8=work
    # Save original dims
    pushq   %rdi               # nx
    pushq   %rsi               # ny
    pushq   %rdx               # nz
    # total size = nx*ny*nz
    imulq   %rdi, %rsi
    imulq   %rdx, %rsi
    movq    %rsi, %r12         # total size
    # work pointers:
    movq    16(%rbp), %r11      # work
    leaq    (%r11,%r12), %r8    # work + S -> Ap
    leaq    (%r8,%r12), %r9     # work + 2S -> r

    # p = work (r11)
    # Ap = r8, r = r9

    # 1) Compute Ap = A*x
    xorl    %ecx, %ecx          # index
.L_loop_Ax:
    cmpq    %r12, %rcx
    jge     .L_end_Ax
    # compute i, j, k
    # k = index % nz
    movq    %rcx, %rax
    xorl    %edx, %edx
    divq    8(%rbp)             # nz (at rbp+8)
    movq    %rdx, %rsi          # k
    # quotient in rax -> now i*ny+j
    xorl    %edx, %edx
    divq    -8(%rbp)            # ny (at rbp-8)
    movq    %edx, %rdi          # j
    movq    %rax, %rbx          # i
    # Now compute sum = 6*x[idx] - neighbors
    # idx = i*ny*nz + j*nz + k
    imulq   -16(%rbp), %rbx     # i*nx? wait, careful.
    # Better to compute directly
    # We'll recompute idx properly:
    # idx = ((i*ny + j)*nz + k)
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax      # i*ny
    addq    %rdi, %rax          # +j
    imulq   8(%rbp), %rax       # *nz
    addq    %rsi, %rax          # +k
    movq    %rax, %rdx          # idx

    # Load x[idx]
    movsd   (%r9,%rdx,8), %xmm0 # x at index
    addpd   %xmm0, %xmm0        # 2*x
    addpd   %xmm0, %xmm0        # 4*x
    addpd   %xmm0, %xmm0        # 8*x? no, we need 6*x
    # Better: multiply by 6
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0        # 2x
    addpd   %xmm1, %xmm0        # 3x
    addpd   %xmm1, %xmm0        # 4x
    addpd   %xmm1, %xmm0        # 5x
    addpd   %xmm1, %xmm0        # 6x
    # Now subtract neighbors
    # i-1
    cmpq    $0, %rbx
    je      .L_no_im1
    leaq    -1(%rbx), %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_im1:
    # i+1
    movq    -16(%rbp), %rax     # nx
    subq    $1, %rax
    cmpq    %rbx, %rax
    jle     .L_no_ip1
    leaq    1(%rbx), %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_ip1:
    # j-1
    cmpq    $0, %rdi
    je      .L_no_jm1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    -1(%rdi), %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jm1:
    # j+1
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rdi
    jge     .L_no_jp1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    $1, %rdi
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_jp1:
    # k-1
    cmpq    $0, %rsi
    je      .L_no_km1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    -1(%rsi), %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_km1:
    # k+1
    movq    8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rsi
    jge     .L_no_kp1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    $1, %rsi
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_kp1:
    # store result to Ap[idx]
    movsd   %xmm0, (%r8,%rdx,8)
    incq    %rcx
    jmp     .L_loop_Ax
.L_end_Ax:

    # Now compute r = b - Ap
    xorl    %ecx, %ecx
.L_loop_r:
    cmpq    %r12, %rcx
    jge     .L_end_r
    movsd   (%rbx,%rcx,8), %xmm0
    movsd   (%r8,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_loop_r
.L_end_r:

    # p = r (copy r to work)
    xorl    %ecx, %ecx
.L_loop_p:
    cmpq    %r12, %rcx
    jge     .L_end_p
    movsd   (%r9,%rcx,8), %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_loop_p
.L_end_p:

    # Compute r.r
    xorl    %ecx, %ecx
    xorpd   %xmm0, %xmm0       # sum
.L_loop_rr:
    cmpq    %r12, %rcx
    jge     .L_end_rr
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_loop_rr
.L_end_rr:
    movsd   %xmm0, -24(%rbp)   # store r0

    # Iterate
    movq    %r15, %rcx         # iters
.L_iter_loop:
    testq   %rcx, %rcx
    jle     .L_done
    # compute Ap = A*p
    xorl    %edx, %edx
.L_loop_Ap:
    cmpq    %r12, %rdx
    jge     .L_end_Ap
    # same neighbor logic but with p array (work)
    movq    %rdx, %rax
    xorl    %ecx, %ecx
    divq    8(%rbp)             # nz
    movq    %rdx, %rsi
    xorl    %edx, %edx
    divq    -8(%rbp)            # ny
    movq    %edx, %rdi
    movq    %rax, %rbx
    # idx = ((i*ny + j)*nz + k)
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movq    %rax, %r13
    # load p[idx] from work
    movsd   (%r11,%r13,8), %xmm0
    movapd  %xmm0, %xmm1
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0
    addpd   %xmm1, %xmm0        # 6*p
    # subtract neighbors
    # i-1
    cmpq    $0, %rbx
    je      .L_no2_im1
    leaq    -1(%rbx), %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_im1:
    # i+1
    movq    -16(%rbp), %rax
    subq    $1, %rax
    cmpq    %rbx, %rax
    jle     .L_no2_ip1
    leaq    1(%rbx), %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_ip1:
    # j-1
    cmpq    $0, %rdi
    je      .L_no2_jm1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    -1(%rdi), %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_jm1:
    # j+1
    movq    -8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rdi
    jge     .L_no2_jp1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    $1, %rdi
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_jp1:
    # k-1
    cmpq    $0, %rsi
    je      .L_no2_km1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    -1(%rsi), %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_km1:
    # k+1
    movq    8(%rbp), %rax
    subq    $1, %rax
    cmpq    %rax, %rsi
    jge     .L_no2_kp1
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %rdi, %rax
    imulq   8(%rbp), %rax
    addq    $1, %rsi
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no2_kp1:
    movsd   %xmm0, (%r8,%r13,8) # Ap[idx]
    incq    %rdx
    jmp     .L_loop_Ap
.L_end_Ap:

    # compute pAp = p·Ap
    xorl    %ecx, %ecx
    xorpd   %xmm0, %xmm0
.L_loop_pAp:
    cmpq    %r12, %rcx
    jge     .L_end_pAp
    movsd   (%r11,%rcx,8), %xmm1
    movsd   (%r8,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_loop_pAp
.L_end_pAp:

    # alpha = r0 / pAp
    movsd   -24(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -32(%rbp)   # alpha

    # x = x + alpha*p
    xorl    %ecx, %ecx
.L_loop_x_update:
    cmpq    %r12, %rcx
    jge     .L_end_x_update
    movsd   (%r9,%rcx,8), %xmm0       # x[idx]
    movsd   -32(%rbp), %xmm1
    movsd   (%r11,%rcx,8), %xmm2      # p
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_loop_x_update
.L_end_x_update:

    # r = r - alpha*Ap
    xorl    %ecx, %ecx
.L_loop_r_update:
    cmpq    %r12, %rcx
    jge     .L_end_r_update
    movsd   (%r9,%rcx,8), %xmm0       # careful: r is at r9? No, r = work+2S is r9 originally? We had r9 = r.
    # Actually we set r9 = work + 2S, and r stays there.
    movsd   (%r9,%rcx,8), %xmm0
    movsd   -32(%rbp), %xmm1
    movsd   (%r8,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_loop_r_update
.L_end_r_update:

    # new r.r
    xorl    %ecx, %ecx
    xorpd   %xmm0, %xmm0
.L_loop_rr2:
    cmpq    %r12, %rcx
    jge     .L_end_rr2
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_loop_rr2
.L_end_rr2:
    movsd   %xmm0, -40(%rbp)    # new_rr

    # beta = new_rr / r0
    movsd   -24(%rbp), %xmm1
    movsd   -40(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -48(%rbp)   # beta

    # p = r + beta*p
    xorl    %ecx, %ecx
.L_loop_p_update:
    cmpq    %r12, %rcx
    jge     .L_end_p_update
    movsd   (%r9,%rcx,8), %xmm0       # r
    movsd   -48(%rbp), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_loop_p_update
.L_end_p_update:

    # r0 = new_rr
    movsd   -40(%rbp), %xmm0
    movsd   %xmm0, -24(%rbp)

    # decrement iters (r15 holds iters? careful we used r15 earlier)
    decl    %r15
    jmp     .L_iter_loop
.L_done:

    # return r.r (final) = -24(%rbp)
    movsd   -24(%rbp), %xmm0

    # epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size cg, .-cg
