    .text
    .globl  cg
    .type   cg, @function

cg:
    # Arguments:
    #   rdi = nx, rsi = ny, rdx = nz, rcx = iters
    #   r8  = b, r9  = x
    #   stack + 8 = work   (since return address is on top)

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp              # alignment, and store locals

    # Work pointer: at [rbp+16]
    mov     16(%rbp), %r10         # r10 = work

    # Compute n = nx*ny*nz
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, -32(%rbp)        # store n

    # Save pointers and sizes for later
    mov     %rdi, -40(%rbp)        # nx
    mov     %rsi, -48(%rbp)        # ny
    mov     %rdx, -56(%rbp)        # nz
    mov     %r8, -64(%rbp)         # b
    mov     %r9, -72(%rbp)         # x

    # r = work
    mov     %r10, %r11
    # p = work + n
    mov     %r10, %r12
    add     %rax, %r12
    # q = work + 2n
    lea     (%r10,%rax,2), %r13

    # -----------------------------------------------------------------
    # 1) apply(nx,ny,nz, x, q)
    mov     -40(%rbp), %rdi
    mov     -48(%rbp), %rsi
    mov     -56(%rbp), %rdx
    mov     -72(%rbp), %rcx       # u = x
    mov     %r13, %r8             # v = q
    call    apply_internal

    # 2) r[i] = b[i] - q[i]; p[i] = r[i]
    mov     -64(%rbp), %r14       # b
    mov     -72(%rbp), %r15       # x (not needed here except maybe)
    mov     -32(%rbp), %rax       # n
    xor     %ecx, %ecx
.Linit_loop:
    cmp     %rax, %rcx
    jge     .Linit_done
    vmovsd  (%r14,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)   # r[i]
    vmovsd  %xmm0, (%r12,%rcx,8)   # p[i]
    inc     %rcx
    jmp     .Linit_loop
.Linit_done:

    # 3) rr = dot(n, r, r)
    mov     %r11, %rsi
    mov     %r11, %rdx
    mov     %rax, %rdi
    call    dot_internal
    vmovsd  %xmm0, -24(%rbp)       # rr

    # if iters == 0, skip loop
    mov     -56(%rbp), %rax        # iters was in rcx, but we stored elsewhere? Actually we saved rcx? 
    # rcx moved; better restore iters before loop
    # Let's reload iters from original rcx, but we saved it in -56? Actually we used -56 for nz.
    # Fix: keep iters in a register; let's use rbx.
    mov     %rcx, %rbx             # iters

    test    %rbx, %rbx
    jz      .Lend

    # -----------------------------------------------------------------
.Lcg_loop:
    # apply(nx,ny,nz, p, q)
    mov     -40(%rbp), %rdi
    mov     -48(%rbp), %rsi
    mov     -56(%rbp), %rdx
    mov     %r12, %rcx            # u=p
    mov     %r13, %r8             # v=q
    call    apply_internal

    # alpha = rr / dot(n, p, q)
    mov     %r12, %rsi
    mov     %r13, %rdx
    mov     -32(%rbp), %rdi
    call    dot_internal          # returns in xmm0
    vmovsd  -24(%rbp), %xmm1      # rr
    vdivsd  %xmm0, %xmm1, %xmm0   # alpha = rr / dot
    vmovsd  %xmm0, -16(%rbp)      # store alpha

    # loop: x[i] += alpha*p[i]; r[i] -= alpha*q[i]
    mov     -32(%rbp), %rax       # n
    xor     %ecx, %ecx
.Lupdate1:
    cmp     %rax, %rcx
    jge     .Lupdate1_done
    vmovsd  -16(%rbp), %xmm0
    vmovsd  (%r12,%rcx,8), %xmm1
    vmovsd  -72(%rbp), %r15
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r15,%rcx,8)

    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vfnmadd231sd %xmm0, %xmm1, %xmm2  # r = r - alpha*q
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lupdate1
.Lupdate1_done:

    # rr_new = dot(n, r, r)
    mov     %r11, %rsi
    mov     %r11, %rdx
    mov     -32(%rbp), %rdi
    call    dot_internal
    vmovsd  %xmm0, -8(%rbp)        # rr_new

    # beta = rr_new / rr
    vmovsd  -24(%rbp), %xmm1       # rr
    vdivsd  %xmm1, %xmm0, %xmm0    # beta
    vmovsd  %xmm0, -16(%rbp)       # store beta (temp)

    # update rr = rr_new
    vmovsd  -8(%rbp), %xmm0
    vmovsd  %xmm0, -24(%rbp)

    # p[i] = r[i] + beta*p[i]
    mov     -32(%rbp), %rax
    xor     %ecx, %ecx
.Lupdate2:
    cmp     %rax, %rcx
    jge     .Lupdate2_done
    vmovsd  -16(%rbp), %xmm0       # beta
    vmovsd  (%r12,%rcx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm1   # tmp = beta*p[i]
    vmovsd  (%r11,%rcx,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rcx,8)
    inc     %rcx
    jmp     .Lupdate2
.Lupdate2_done:

    dec     %rbx
    jnz     .Lcg_loop

.Lend:
    # return rr
    vmovsd  -24(%rbp), %xmm0

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

# ---------------------------------------------------------------------
# apply_internal(nx, ny, nz, u, v)  -- rdi,rsi,rdx,rcx,r8
# (No call to other functions, pure helper)
apply_internal:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Store dims
    mov     %rdi, -24(%rbp)   # nx
    mov     %rsi, -32(%rbp)   # ny
    mov     %rdx, -40(%rbp)   # nz

    # Precompute ny*nz for strides
    mov     %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, -48(%rbp)   # ynz

    # Loop i,j,k
    xor     %r14, %r14        # i
.Li:
    mov     -24(%rbp), %rax
    cmp     %rax, %r14
    jge     .Ldone_apply

    xor     %r15, %r15        # j
.Lj:
    mov     -32(%rbp), %rax
    cmp     %rax, %r15
    jge     .Lnext_i

    xor     %r12, %r12        # k
.Lk:
    mov     -40(%rbp), %rax
    cmp     %rax, %r12
    jge     .Lnext_j

    # compute c = (i*ny + j)*nz + k
    mov     %r14, %rax
    imul    -32(%rbp), %rax
    add     %r15, %rax
    imul    -40(%rbp), %rax
    add     %r12, %rax
    mov     %rax, -56(%rbp)   # c

    # s = 6*u[c]
    mov     (%rcx,%rax,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0      # 6*u[c]

    # if i>0  s -= u[c - ny*nz]
    mov     -48(%rbp), %rax
    mov     -56(%rbp), %rdx
    cmp     $0, %r14
    jle     .Lno_left
    sub     %rax, %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_left:
    # if i<nx-1 s -= u[c+ynz]
    mov     -24(%rbp), %rax
    dec     %rax
    cmp     %rax, %r14
    jge     .Lno_right
    mov     -56(%rbp), %rdx
    add     -48(%rbp), %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_right:

    # if j>0 s -= u[c - nz]
    mov     -40(%rbp), %rax    # nz
    mov     -56(%rbp), %rdx
    cmp     $0, %r15
    jle     .Lno_down
    sub     %rax, %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_down:
    # if j<ny-1 s -= u[c + nz]
    mov     -32(%rbp), %rax
    dec     %rax
    cmp     %rax, %r15
    jge     .Lno_up
    mov     -56(%rbp), %rdx
    add     -40(%rbp), %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_up:

    # if k>0 s -= u[c-1]
    mov     -56(%rbp), %rdx
    cmp     $0, %r12
    jle     .Lno_bk
    dec     %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_bk:
    # if k<nz-1 s -= u[c+1]
    mov     -40(%rbp), %rax
    dec     %rax
    cmp     %rax, %r12
    jge     .Lno_fk
    mov     -56(%rbp), %rdx
    inc     %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_fk:

    # v[c] = s
    mov     -56(%rbp), %rax
    vmovsd  %xmm0, (%r8,%rax,8)

    inc     %r12
    jmp     .Lk
.Lnext_j:
    inc     %r15
    jmp     .Lj
.Lnext_i:
    inc     %r14
    jmp     .Li
.Ldone_apply:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------------
# dot_internal(n, a, b)  -- rdi, rsi, rdx
dot_internal:
    xorps   %xmm0, %xmm0
    xor     %rax, %rax
.Ldot_loop:
    cmp     %rdi, %rax
    jge     .Ldot_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Ldot_loop
.Ldot_done:
    ret

    .section .note.GNU-stack,"",@progbits
