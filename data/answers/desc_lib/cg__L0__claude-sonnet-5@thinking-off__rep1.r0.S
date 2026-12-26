# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# System V AMD64:
# rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp)=work (at entry)
#
# Internal helper apply_fn(nx,ny,nz,u,v): computes v = A*u (7-point stencil)
#   Called via "call" to a local label; args passed in rdi,rsi,rdx,rcx,r8r9? -> we define
#   our own convention: apply_fn(rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v)
#   Clobbers: rax, r9-r15, xmm0-xmm7 (caller must save anything needed across calls)
#
# Internal helper dot_fn(rdi=n, rsi=a, rdx=b) -> returns sum in xmm0
#   Clobbers: rax, rcx, xmm0-xmm7

    .text
    .globl cg
    .type cg, @function

# Stack frame layout (after prologue), relative to rbp (we set up a frame pointer):
#   We'll just use a fixed-size local area on rsp for all persistent variables,
#   since apply_fn/dot_fn don't touch the stack below our frame (they are leaf, no calls).
#
# Local variable offsets from frame base (call it FB = rsp after sub):
#   0  : nx
#   8  : ny
#   16 : nz
#   24 : iters
#   32 : b
#   40 : x
#   48 : n
#   56 : r ptr
#   64 : p ptr
#   72 : q ptr
#   80 : rr (double)
#   88 : alpha (double)
#   96 : beta (double)
#   104: rr_new (double)
#   112: loop counter it
#   120: tmp dot result for pq
# total frame size: 128 bytes, plus we need 16-byte alignment handling.

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # at this point 6 pushes done (48 bytes), plus return addr (8) = 56 bytes pushed
    # original stack arg 'work' was at [rsp+8] before any push; now at [rsp+8+48]=[rsp+56]
    movq    56(%rsp), %rax     # work pointer (before allocating frame)

    sub     $128, %rsp         # allocate local frame; rsp now 16-byte aligned if it was aligned at entry+... we ensure below

    # Store initial args into frame
    movq    %rdi, 0(%rsp)      # nx
    movq    %rsi, 8(%rsp)      # ny
    movq    %rdx, 16(%rsp)     # nz
    movq    %rcx, 24(%rsp)     # iters
    movq    %r8,  32(%rsp)     # b
    movq    %r9,  40(%rsp)     # x
    movq    %rax, 48(%rsp)     # temporarily store work ptr at slot for n (will overwrite)

    # compute n = nx*ny*nz
    movq    0(%rsp), %rdi
    imulq   8(%rsp), %rdi
    imulq   16(%rsp), %rdi
    # work ptr is in 48(%rsp) currently; move to a temp reg first
    movq    48(%rsp), %rbx      # rbx = work
    movq    %rdi, 48(%rsp)      # n stored

    # r = work, p = work+n, q = work+2n
    leaq    (%rbx), %rax
    movq    %rax, 56(%rsp)      # r
    leaq    (%rbx, %rdi, 8), %rax
    movq    %rax, 64(%rsp)      # p
    leaq    (%rbx, %rdi, 16), %rax
    movq    %rax, 72(%rsp)      # q

    # ---- apply(nx,ny,nz, x, q) ----
    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    40(%rsp), %rcx      # u = x
    movq    72(%rsp), %r8       # v = q
    call    apply_fn

    # r[i] = b[i] - q[i]; p[i] = r[i]
    movq    48(%rsp), %rbp      # n
    movq    32(%rsp), %r14      # b
    movq    72(%rsp), %r15      # q
    movq    56(%rsp), %r12      # r
    movq    64(%rsp), %r13      # p
    xorq    %rax, %rax
.init_vec:
    movq    %rbp, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .init_tail
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd (%r15,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .init_vec
.init_tail:
    cmpq    %rbp, %rax
    jge     .init_end
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rax,8)
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .init_tail
.init_end:

    # rr = dot(n, r, r)
    movq    48(%rsp), %rdi
    movq    56(%rsp), %rsi
    movq    56(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 80(%rsp)    # rr

    movq    $0, 112(%rsp)      # it = 0

.iter_loop:
    movq    112(%rsp), %rax
    cmpq    24(%rsp), %rax
    jge     .iter_done

    # apply(nx,ny,nz, p, q)
    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    64(%rsp), %rcx     # u = p
    movq    72(%rsp), %r8      # v = q
    call    apply_fn

    # pq = dot(n, p, q)
    movq    48(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    72(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 120(%rsp)   # pq

    # alpha = rr / pq
    movsd   80(%rsp), %xmm0    # rr
    movsd   120(%rsp), %xmm1   # pq
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)    # alpha

    # x[i] += alpha*p[i]; r[i] -= alpha*q[i]
    movq    48(%rsp), %rbp     # n
    movq    40(%rsp), %r14     # x
    movq    64(%rsp), %r13     # p
    movq    56(%rsp), %r12     # r
    movq    72(%rsp), %r15     # q
    vbroadcastsd 88(%rsp), %ymm3   # alpha broadcast
    xorq    %rax, %rax
.upd_vec:
    movq    %rbp, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .upd_tail
    vmovupd (%r14,%rax,8), %ymm0      # x
    vmovupd (%r13,%rax,8), %ymm1      # p
    vfmadd231pd %ymm3, %ymm1, %ymm0   # x += alpha*p  (ymm0 = ymm1*ymm3 + ymm0)
    vmovupd %ymm0, (%r14,%rax,8)

    vmovupd (%r12,%rax,8), %ymm4      # r
    vmovupd (%r15,%rax,8), %ymm5      # q
    vmulpd  %ymm3, %ymm5, %ymm6       # alpha*q
    vsubpd  %ymm6, %ymm4, %ymm7       # r - alpha*q
    vmovupd %ymm7, (%r12,%rax,8)

    addq    $4, %rax
    jmp     .upd_vec
.upd_tail:
    cmpq    %rbp, %rax
    jge     .upd_end
    movsd   88(%rsp), %xmm3s   # not a real reg name; fix: reuse scalar alpha from memory
    movsd   88(%rsp), %xmm2    # alpha scalar
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rax,8)

    movsd   (%r12,%rax,8), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rax,8)

    incq    %rax
    jmp     .upd_tail
.upd_end:

    # rr_new = dot(n, r, r)
    movq    48(%rsp), %rdi
    movq    56(%rsp), %rsi
    movq    56(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 104(%rsp)   # rr_new

    # beta = rr_new / rr
    movsd   104(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)    # beta

    # rr = rr_new
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)

    # p[i] = r[i] + beta*p[i]
    movq    48(%rsp), %rbp
    movq    56(%rsp), %r12     # r
    movq    64(%rsp), %r13     # p
    vbroadcastsd 96(%rsp), %ymm3
    xorq    %rax, %rax
.p_vec:
    movq    %rbp, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .p_tail
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vfmadd231pd %ymm3, %ymm1, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p_vec
.p_tail:
    cmpq    %rbp, %rax
    jge     .p_end
    movsd   96(%rsp), %xmm2
    movsd   (%r12,%rax,8), %xmm0
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .p_tail
.p_end:

    movq    112(%rsp), %rax
    incq    %rax
    movq    %rax, 112(%rsp)
    jmp     .iter_loop

.iter_done:
    movsd   80(%rsp), %xmm0     # return rr

    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cg, .-cg

# ---------------------------------------------------------------
# apply_fn: v = A*u (7-point stencil), leaf function
#   in: rdi=nx, rsi=ny, rdz... wait rdx=nz, rcx=u, r8=v
#   clobbers: rax, rcx(as loop reg copies), r9-r15, xmm0-xmm5
# ---------------------------------------------------------------
    .type apply_fn, @function
apply_fn:
    # Save nx,ny,nz,u,v into stable regs
    movq    %rdi, %r9      # nx
    movq    %rsi, %r10     # ny
    movq    %rdx, %r11     # nz
    movq    %rcx, %r12     # u
    movq    %r8,  %r13     # v

    movq    %r10, %r14
    imulq   %r11, %r14     # r14 = ny*nz  (stride for i)

    xorq    %rbx, %rbx     # i = 0
.ap_i_loop:
    cmpq    %r9, %rbx
    jge     .ap_i_done

    xorq    %rbp, %rbp     # j = 0
.ap_j_loop:
    cmpq    %r10, %rbp
    jge     .ap_j_done

    # base index for (i,j,0): c0 = (i*ny + j)*nz
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %rbp, %rax
    imulq   %r11, %rax     # rax = c0

    xorq    %rcx, %rcx     # k = 0
.ap_k_loop:
    cmpq    %r11, %rcx
    jge     .ap_k_done

    movq    %rax, %r8      # c = c0 + k
    addq    %rcx, %r8

    movsd   (%r12,%r8,8), %xmm0
    movsd   .six(%rip), %xmm1
    mulsd   %xmm1, %xmm0        # s = 6*u[c]

    # i > 0
    testq   %rbx, %rbx
    jz      .ap_skip_im
    movq    %r8, %r15
    subq    %r14, %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_im:
    # i < nx-1
    movq    %r9, %r15
    decq    %r15
    cmpq    %r15, %rbx
    jge     .ap_skip_ip
    movq    %r8, %r15
    addq    %r14, %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_ip:
    # j > 0
    testq   %rbp, %rbp
    jz      .ap_skip_jm
    movq    %r8, %r15
    subq    %r11, %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_jm:
    # j < ny-1
    movq    %r10, %r15
    decq    %r15
    cmpq    %r15, %rbp
    jge     .ap_skip_jp
    movq    %r8, %r15
    addq    %r11, %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_jp:
    # k > 0
    testq   %rcx, %rcx
    jz      .ap_skip_km
    movq    %r8, %r15
    decq    %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_km:
    # k < nz-1
    movq    %r11, %r15
    decq    %r15
    cmpq    %r15, %rcx
    jge     .ap_skip_kp
    movq    %r8, %r15
    incq    %r15
    movsd   (%r12,%r15,8), %xmm2
    subsd   %xmm2, %xmm0
.ap_skip_kp:

    movsd   %xmm0, (%r13,%r8,8)

    incq    %rcx
    jmp     .ap_k_loop
.ap_k_done:

    incq    %rbp
    jmp     .ap_j_loop
.ap_j_done:

    incq    %rbx
    jmp     .ap_i_loop
.ap_i_done:
    ret
    .size apply_fn, .-apply_fn

# ---------------------------------------------------------------
# dot_fn: result = dot(n, a, b), leaf function
#   in: rdi=n, rsi=a, rdx=b
#   out: xmm0
#   clobbers: rax, rcx, xmm0-xmm4, ymm0-ymm4
# ---------------------------------------------------------------
    .type dot_fn, @function
dot_fn:
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq    %rax, %rax
.dot_vec:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      .dot_tail
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dot_vec
.dot_tail:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dot_scalar:
    cmpq    %rdi, %rax
    jge     .dot_done
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dot_scalar
.dot_done:
    ret
    .size dot_fn, .-dot_fn

    .section .rodata
    .align 8
.six:
    .double 6.0
