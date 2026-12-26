/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 calling convention:
 *   rdi = nx
 *   rsi = ny
 *   rdx = nz
 *   rcx = iters
 *   r8  = b
 *   r9  = x
 *   work passed on stack (7th integer arg)
 *
 * work layout: r (n doubles), p (n doubles), q (n doubles)
 */

.text
.globl cg
.type cg,@function

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes; need to keep 16-byte alignment for calls.
       At entry, rsp%16==0 and return addr pushed, so rsp%16==8.
       After 6 pushes (48 bytes, multiple of 16), rsp%16==8 still.
       We'll sub 8 to realign to 0, giving us a scratch slot too. */
    sub     $8, %rsp
    /* Now rsp is 16-aligned. Stack so far: 48+8=56 bytes pushed since entry.
       Original arg7 (work) is at [entry_rsp + 8] = [rsp + 56 + 8] = [rsp + 64] */
    mov     64(%rsp), %r10   /* work pointer */

    /* Save sizes and pointers into callee-saved regs */
    mov     %rdi, %rbx      /* nx */
    mov     %rsi, %rbp      /* ny */
    mov     %rdx, %r12      /* nz */
    mov     %rcx, %r13      /* iters */
    mov     %r8,  %r14      /* b */
    mov     %r9,  %r15      /* x */

    /* compute n = nx*ny*nz */
    mov     %rbx, %rax
    imul    %rbp, %rax
    imul    %r12, %rax
    mov     %rax, %r11      /* n */

    /* r = work + 0, p = work + n, q = work + 2n */
    lea     (%r10, %r11, 8), %r9   /* p pointer = work + n*8 */
    lea     (%r9, %r11, 8), %r8    /* q pointer = p + n*8 */

    /* Allocate frame for locals; keep 16-byte alignment (64 bytes) */
    sub     $64, %rsp
    /* [rsp+0]=r, [rsp+8]=p, [rsp+16]=q, [rsp+24]=n,
       [rsp+32]=rr, [rsp+40]=alpha, [rsp+48]=beta */
    mov     %r10, 0(%rsp)
    mov     %r9,  8(%rsp)
    mov     %r8,  16(%rsp)
    mov     %r11, 24(%rsp)

    /* ---- Compute r = A(x); then r = b - r; rr = r.r ---- */
    mov     %r15, %rdi       /* src = x */
    mov     0(%rsp), %rsi    /* dst = r */
    call    apply_A

    mov     %r14, %rdi       /* b */
    mov     0(%rsp), %rsi    /* r */
    mov     24(%rsp), %rdx   /* n */
    call    sub_from_b_and_dot
    movsd   %xmm0, 32(%rsp)  /* rr */

    /* p = r  (copy) */
    mov     8(%rsp), %rdi
    mov     0(%rsp), %rsi
    mov     24(%rsp), %rdx
    call    vec_copy

    /* ---- main loop ---- */
    mov     %r13, %r11       /* iters counter */
    test    %r11, %r11
    jle     .Ldone

.Literloop:
    /* q = A(p) */
    mov     8(%rsp), %rdi    /* p */
    mov     16(%rsp), %rsi   /* q */
    call    apply_A

    /* pq = p . q */
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     24(%rsp), %rdx
    call    dot_product
    movsd   %xmm0, %xmm1     /* pq */

    movsd   32(%rsp), %xmm0  /* rr */
    divsd   %xmm1, %xmm0     /* alpha = rr / pq */
    movsd   %xmm0, 40(%rsp)  /* alpha */

    /* x = x + alpha*p */
    mov     %r15, %rdi       /* x */
    mov     8(%rsp), %rsi    /* p */
    movsd   40(%rsp), %xmm0
    mov     24(%rsp), %rdx
    call    axpy

    /* r = r - alpha*q */
    mov     0(%rsp), %rdi    /* r */
    mov     16(%rsp), %rsi   /* q */
    movsd   40(%rsp), %xmm0
    xorpd   %xmm2, %xmm2
    subsd   %xmm0, %xmm2     /* -alpha */
    movsd   %xmm2, %xmm0
    mov     24(%rsp), %rdx
    call    axpy

    /* rr_new = r.r */
    mov     0(%rsp), %rdi
    mov     0(%rsp), %rsi
    mov     24(%rsp), %rdx
    call    dot_product
    movsd   %xmm0, %xmm3     /* rr_new */

    /* beta = rr_new / rr */
    movsd   32(%rsp), %xmm0
    movsd   %xmm3, %xmm4
    divsd   %xmm0, %xmm4
    movsd   %xmm4, 48(%rsp)

    /* p = p*beta + r */
    mov     8(%rsp), %rdi
    mov     0(%rsp), %rsi
    movsd   48(%rsp), %xmm0
    mov     24(%rsp), %rdx
    call    pbeta_plus_r

    /* rr = rr_new */
    movsd   %xmm3, 32(%rsp)

    dec     %r11
    jnz     .Literloop

.Ldone:
    movsd   32(%rsp), %xmm0  /* return rr */

    add     $64, %rsp
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size cg, .-cg

/*
 * apply_A: dst[idx] = 6*src[idx] - sum of in-range neighbours
 * rdi = src, rsi = dst
 * Uses nx=rbx, ny=rbp, nz=r12 (callee-saved, set up by cg, untouched here)
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm0-xmm2
 */
apply_A:
    push    %rdi             /* src */
    push    %rsi             /* dst */

    mov     %rdi, %r8         /* src ptr */
    mov     %rsi, %r9         /* dst ptr */

    xor     %rax, %rax        /* i */
.LA_i:
    cmp     %rbx, %rax
    jge     .LA_i_done
    xor     %rcx, %rcx        /* j */
.LA_j:
    cmp     %rbp, %rcx
    jge     .LA_j_done
    xor     %rdx, %rdx        /* k */
.LA_k:
    cmp     %r12, %rdx
    jge     .LA_k_done

    /* idx = (i*ny + j)*nz + k */
    mov     %rax, %r10
    imul    %rbp, %r10
    add     %rcx, %r10
    imul    %r12, %r10
    add     %rdx, %r10

    movsd   (%r8,%r10,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1      /* xmm1 = 6*center */

    /* i-1 neighbour */
    test    %rax, %rax
    jz      .LA_no_im1
    mov     %rax, %r11
    dec     %r11
    imul    %rbp, %r11
    add     %rcx, %r11
    imul    %r12, %r11
    add     %rdx, %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_im1:

    /* i+1 neighbour */
    lea     1(%rax), %r11
    cmp     %rbx, %r11
    jge     .LA_no_ip1
    imul    %rbp, %r11
    add     %rcx, %r11
    imul    %r12, %r11
    add     %rdx, %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_ip1:

    /* j-1 neighbour */
    test    %rcx, %rcx
    jz      .LA_no_jm1
    mov     %rax, %r11
    imul    %rbp, %r11
    lea     -1(%rcx), %r14
    add     %r14, %r11
    imul    %r12, %r11
    add     %rdx, %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_jm1:

    /* j+1 neighbour */
    lea     1(%rcx), %r14
    cmp     %rbp, %r14
    jge     .LA_no_jp1
    mov     %rax, %r11
    imul    %rbp, %r11
    add     %r14, %r11
    imul    %r12, %r11
    add     %rdx, %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_jp1:

    /* k-1 neighbour */
    test    %rdx, %rdx
    jz      .LA_no_km1
    mov     %r10, %r11
    dec     %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_km1:

    /* k+1 neighbour */
    lea     1(%rdx), %r14
    cmp     %r12, %r14
    jge     .LA_no_kp1
    mov     %r10, %r11
    inc     %r11
    movsd   (%r8,%r11,8), %xmm2
    subsd   %xmm2, %xmm1
.LA_no_kp1:

    movsd   %xmm1, (%r9,%r10,8)

    inc     %rdx
    jmp     .LA_k
.LA_k_done:
    inc     %rcx
    jmp     .LA_j
.LA_j_done:
    inc     %rax
    jmp     .LA_i
.LA_i_done:

    pop     %rsi
    pop     %rdi
    ret

/*
 * sub_from_b_and_dot: r[i] = b[i] - r[i]; returns sum(r[i]*r[i]) in xmm0
 * rdi = b, rsi = r (in/out), rdx = n
 */
sub_from_b_and_dot:
    xorpd   %xmm0, %xmm0
    xor     %rcx, %rcx
.LSFD_loop:
    cmp     %rdx, %rcx
    jge     .LSFD_done
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1       /* b - r */
    movsd   %xmm1, (%rsi,%rcx,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .LSFD_loop
.LSFD_done:
    ret

/*
 * vec_copy: dst[i] = src[i], rdi=dst, rsi=src, rdx=n
 */
vec_copy:
    xor     %rcx, %rcx
.LVC_loop:
    cmp     %rdx, %rcx
    jge     .LVC_done
    movsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .LVC_loop
.LVC_done:
    ret

/*
 * dot_product: returns sum(a[i]*b[i]) in xmm0
 * rdi = a, rsi = b, rdx = n
 */
dot_product:
    xorpd   %xmm0, %xmm0
    xor     %rcx, %rcx
.LDP_loop:
    cmp     %rdx, %rcx
    jge     .LDP_done
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .LDP_loop
.LDP_done:
    ret

/*
 * axpy: dst[i] = dst[i] + scalar*src[i]
 * rdi = dst, rsi = src, xmm0 = scalar, rdx = n
 */
axpy:
    xor     %rcx, %rcx
.LAXPY_loop:
    cmp     %rdx, %rcx
    jge     .LAXPY_done
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .LAXPY_loop
.LAXPY_done:
    ret

/*
 * pbeta_plus_r: p[i] = p[i]*beta + r[i]
 * rdi = p (in/out), rsi = r, xmm0 = beta, rdx = n
 */
pbeta_plus_r:
    xor     %rcx, %rcx
.LPBR_loop:
    cmp     %rdx, %rcx
    jge     .LPBR_done
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .LPBR_loop
.LPBR_done:
    ret
