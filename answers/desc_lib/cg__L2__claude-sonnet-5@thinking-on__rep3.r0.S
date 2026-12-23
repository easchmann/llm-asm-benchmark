# x86-64 SysV AT&T syntax assembly implementation of conjugate gradient
# for the 7-point Laplacian on an nx x ny x nz grid with zero Dirichlet
# boundary conditions.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work);
#
# work must have 3*nx*ny*nz doubles of scratch space.
#
# Internal calling convention for helper routines in this file:
#   - They only ever use xmm0, xmm1, xmm2 as scratch/argument/return
#     floating point registers, so a caller may keep other state in
#     xmm3.. across calls to them.
#   - Standard SysV integer argument registers are used for integer
#     arguments (rdi, rsi, rdx, rcx, r8, r9, in that order).
#   - cg_stencil may use rbx, rbp, r12-r15 internally but preserves them.

    .text

# -----------------------------------------------------------------
# void cg_dotprod(long n, const double *a, const double *b)  -> xmm0
#   returns sum_{i=0}^{n-1} a[i]*b[i]
#   rdi = n, rsi = a, rdx = b
# -----------------------------------------------------------------
cg_dotprod:
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.Ldp_loop:
    cmp     %rdi, %rax
    jge     .Ldp_done
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Ldp_loop
.Ldp_done:
    ret

# -----------------------------------------------------------------
# void cg_vsub(long n, const double *a, const double *b, double *dst)
#   dst[i] = a[i] - b[i]
#   rdi = n, rsi = a, rdx = b, rcx = dst
# -----------------------------------------------------------------
cg_vsub:
    xor     %rax, %rax
.Lvs_loop:
    cmp     %rdi, %rax
    jge     .Lvs_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lvs_loop
.Lvs_done:
    ret

# -----------------------------------------------------------------
# void cg_vcopy(long n, const double *src, double *dst)
#   dst[i] = src[i]
#   rdi = n, rsi = src, rdx = dst
# -----------------------------------------------------------------
cg_vcopy:
    xor     %rax, %rax
.Lvc_loop:
    cmp     %rdi, %rax
    jge     .Lvc_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lvc_loop
.Lvc_done:
    ret

# -----------------------------------------------------------------
# void cg_axpy(long n, double *x, const double *y, double alpha(xmm0))
#   x[i] += alpha * y[i]
#   rdi = n, rsi = x, rdx = y, xmm0 = alpha
# -----------------------------------------------------------------
cg_axpy:
    xor     %rax, %rax
.Lax_loop:
    cmp     %rdi, %rax
    jge     .Lax_done
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rsi,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi,%rax,8)
    inc     %rax
    jmp     .Lax_loop
.Lax_done:
    ret

# -----------------------------------------------------------------
# void cg_xpay(long n, const double *r, double *p, double beta(xmm0))
#   p[i] = r[i] + beta * p[i]
#   rdi = n, rsi = r, rdx = p, xmm0 = beta
# -----------------------------------------------------------------
cg_xpay:
    xor     %rax, %rax
.Lxp_loop:
    cmp     %rdi, %rax
    jge     .Lxp_done
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rsi,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lxp_loop
.Lxp_done:
    ret

# -----------------------------------------------------------------
# void cg_stencil(long nx, long ny, long nz, const double *src, double *dst)
#   dst = A * src  (7-point Laplacian with zero Dirichlet boundary)
#   rdi = nx, rsi = ny, rdz = nz, rcx = src, r8 = dst
#   Uses rbx, rbp, r12-r15 internally (saved/restored), xmm0..xmm2 as scratch.
# -----------------------------------------------------------------
cg_stencil:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r9 = ny*nz*8  (i-stride in bytes)
    mov     %rsi, %r9
    imul    %rdx, %r9
    shl     $3, %r9
    # r10 = nz*8 (j-stride in bytes)
    mov     %rdx, %r10
    shl     $3, %r10
    # boundary limits
    mov     %rdi, %r13
    dec     %r13          # nx-1
    mov     %rsi, %r14
    dec     %r14          # ny-1
    mov     %rdx, %r15
    dec     %r15          # nz-1

    movsd   six(%rip), %xmm2

    xor     %r11, %r11     # i = 0
.Lsa_loop_i:
    cmp     %rdi, %r11
    jge     .Lsa_end_i
    xor     %rbx, %rbx     # j = 0
.Lsa_loop_j:
    cmp     %rsi, %rbx
    jge     .Lsa_end_j
    xor     %rbp, %rbp     # k = 0
.Lsa_loop_k:
    cmp     %rdx, %rbp
    jge     .Lsa_end_k

    movsd   (%rcx), %xmm0
    mulsd   %xmm2, %xmm0

    test    %r11, %r11
    jz      .Lsa_skip_im1
    mov     %rcx, %r12
    sub     %r9, %r12
    movsd   (%r12), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_im1:

    cmp     %r13, %r11
    je      .Lsa_skip_ip1
    mov     %rcx, %r12
    add     %r9, %r12
    movsd   (%r12), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_ip1:

    test    %rbx, %rbx
    jz      .Lsa_skip_jm1
    mov     %rcx, %r12
    sub     %r10, %r12
    movsd   (%r12), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_jm1:

    cmp     %r14, %rbx
    je      .Lsa_skip_jp1
    mov     %rcx, %r12
    add     %r10, %r12
    movsd   (%r12), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_jp1:

    test    %rbp, %rbp
    jz      .Lsa_skip_km1
    movsd   -8(%rcx), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_km1:

    cmp     %r15, %rbp
    je      .Lsa_skip_kp1
    movsd   8(%rcx), %xmm1
    subsd   %xmm1, %xmm0
.Lsa_skip_kp1:

    movsd   %xmm0, (%r8)

    add     $8, %rcx
    add     $8, %r8
    inc     %rbp
    jmp     .Lsa_loop_k
.Lsa_end_k:
    inc     %rbx
    jmp     .Lsa_loop_j
.Lsa_end_j:
    inc     %r11
    jmp     .Lsa_loop_i
.Lsa_end_i:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# -----------------------------------------------------------------
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# -----------------------------------------------------------------
    .globl  cg
cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp
    # local stack: 0(%rsp)=iters, 8(%rsp)=b_ptr, 16(%rsp)=unused

    mov     80(%rsp), %r15     # work_ptr (7th arg, from stack)
    mov     %rdi, %r12         # nx
    mov     %rsi, %r13         # ny
    mov     %rdx, %r14         # nz
    mov     %rcx, 0(%rsp)      # iters
    mov     %r8, 8(%rsp)       # b_ptr
    mov     %r9, %rbp          # x_ptr

    mov     %r12, %rax
    imul    %r13, %rax
    imul    %r14, %rax
    mov     %rax, %rbx         # n = nx*ny*nz

    # persistent registers now:
    #   r12=nx r13=ny r14=nz rbx=n r15=work_ptr rbp=x_ptr
    #   r_ptr  = work_ptr + 0
    #   p_ptr  = work_ptr + n*8
    #   Ap_ptr = work_ptr + n*16

    # --- initial residual: tmp (Ap region) = A * x0 ---
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %r8    # dst = Ap_ptr (temp A*x0)
    mov     %r12, %rdi
    mov     %r13, %rsi
    mov     %r14, %rdx
    mov     %rbp, %rcx          # src = x_ptr
    call    cg_stencil

    # r = b - (A*x0)
    mov     %rbx, %rdi
    mov     8(%rsp), %rsi       # a = b_ptr
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %rdx   # b-operand = Ap_ptr
    mov     %r15, %rcx          # dst = r_ptr
    call    cg_vsub

    # p = r
    mov     %rbx, %rdi
    mov     %r15, %rsi          # src = r_ptr
    lea     (%r15,%rbx,8), %rdx # dst = p_ptr
    call    cg_vcopy

    # rsold = r . r   -> xmm3
    mov     %rbx, %rdi
    mov     %r15, %rsi
    mov     %r15, %rdx
    call    cg_dotprod
    movapd  %xmm0, %xmm3

    mov     0(%rsp), %rax
    test    %rax, %rax
    jz      .Lcg_done

.Lcg_loop:
    # Ap = A * p
    mov     %r12, %rdi
    mov     %r13, %rsi
    mov     %r14, %rdx
    lea     (%r15,%rbx,8), %rcx  # src = p_ptr
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %r8     # dst = Ap_ptr
    call    cg_stencil

    # pAp = p . Ap
    mov     %rbx, %rdi
    lea     (%r15,%rbx,8), %rsi  # p_ptr
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %rdx    # Ap_ptr
    call    cg_dotprod
    movapd  %xmm0, %xmm4          # pAp

    # alpha = rsold / pAp
    movapd  %xmm3, %xmm5
    divsd   %xmm4, %xmm5          # xmm5 = alpha

    # x += alpha * p
    mov     %rbx, %rdi
    mov     %rbp, %rsi            # x_ptr
    lea     (%r15,%rbx,8), %rdx   # p_ptr
    movapd  %xmm5, %xmm0
    call    cg_axpy

    # r -= alpha * Ap
    mov     %rbx, %rdi
    mov     %r15, %rsi             # r_ptr
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %rdx      # Ap_ptr
    xorpd   %xmm1, %xmm1
    subsd   %xmm5, %xmm1           # xmm1 = -alpha
    movapd  %xmm1, %xmm0
    call    cg_axpy

    # rsnew = r . r
    mov     %rbx, %rdi
    mov     %r15, %rsi
    mov     %r15, %rdx
    call    cg_dotprod
    movapd  %xmm0, %xmm6            # rsnew

    # beta = rsnew / rsold
    movapd  %xmm6, %xmm7
    divsd   %xmm3, %xmm7            # xmm7 = beta

    # p = r + beta * p
    mov     %rbx, %rdi
    mov     %r15, %rsi              # r_ptr
    lea     (%r15,%rbx,8), %rdx     # p_ptr
    movapd  %xmm7, %xmm0
    call    cg_xpay

    movapd  %xmm6, %xmm3             # rsold = rsnew

    decq    0(%rsp)
    jnz     .Lcg_loop

.Lcg_done:
    movapd  %xmm3, %xmm0
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 8
six:
    .double 6.0
