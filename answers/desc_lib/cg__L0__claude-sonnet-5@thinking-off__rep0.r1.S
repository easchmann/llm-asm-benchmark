# cg.S
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# System V AMD64 calling convention:
# rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, [rsp+8] = work (7th arg on stack)

.text
.globl cg
.type cg,@function

cg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $160, %rsp

    movq    %rdi, 0(%rsp)      # nx
    movq    %rsi, 8(%rsp)      # ny
    movq    %rdx, 16(%rsp)     # nz
    movq    %rcx, 24(%rsp)     # iters
    movq    %r8,  32(%rsp)     # b
    movq    %r9,  40(%rsp)     # x

    # entry_rsp = current_rsp + 160 + 48 (6 pushes)
    # work_location = entry_rsp + 8 = current_rsp + 216
    movq    216(%rsp), %rax
    movq    %rax, 48(%rsp)     # work

    # n = nx*ny*nz
    movq    0(%rsp), %rax
    imulq   8(%rsp), %rax
    imulq   16(%rsp), %rax
    movq    %rax, 56(%rsp)     # n

    # r = work, p = work + n, q = work + 2n
    movq    48(%rsp), %rax
    movq    %rax, 64(%rsp)     # r
    movq    56(%rsp), %rcx
    leaq    (%rax, %rcx, 8), %rdx
    movq    %rdx, 72(%rsp)     # p
    leaq    (%rdx, %rcx, 8), %rdx
    movq    %rdx, 80(%rsp)     # q

    # apply(nx, ny, nz, x, q)
    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    40(%rsp), %rcx     # x (u)
    movq    80(%rsp), %r8      # q (v)
    call    apply_fn

    # r[i] = b[i] - q[i]; p[i] = r[i];  for i in [0,n)
    movq    56(%rsp), %rcx     # n
    xorq    %rax, %rax
    movq    32(%rsp), %rsi     # b
    movq    80(%rsp), %rdx     # q
    movq    64(%rsp), %rdi     # r
    movq    72(%rsp), %r8      # p
init_loop:
    cmpq    %rcx, %rax
    jge     init_done
    movsd   (%rsi, %rax, 8), %xmm0
    movsd   (%rdx, %rax, 8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi, %rax, 8)
    movsd   %xmm0, (%r8, %rax, 8)
    incq    %rax
    jmp     init_loop
init_done:

    # rr = dot(n, r, r)
    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 88(%rsp)    # rr

    movq    $0, 96(%rsp)       # it = 0

iter_loop:
    movq    96(%rsp), %rax
    cmpq    24(%rsp), %rax
    jge     iter_done

    # apply(nx, ny, nz, p, q)
    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    72(%rsp), %rcx
    movq    80(%rsp), %r8
    call    apply_fn

    # alpha = rr / dot(n, p, q)
    movq    56(%rsp), %rdi
    movq    72(%rsp), %rsi
    movq    80(%rsp), %rdx
    call    dot_fn
    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 104(%rsp)   # alpha

    # x[i] += alpha*p[i]; r[i] -= alpha*q[i]
    movq    56(%rsp), %rcx
    xorq    %rax, %rax
    movq    40(%rsp), %rsi     # x
    movq    72(%rsp), %rdx     # p
    movq    64(%rsp), %rdi     # r
    movq    80(%rsp), %r8      # q
    movsd   104(%rsp), %xmm2   # alpha
upd_loop:
    cmpq    %rcx, %rax
    jge     upd_done
    movsd   (%rdx, %rax, 8), %xmm0   # p[i]
    mulsd   %xmm2, %xmm0             # alpha*p[i]
    movsd   (%rsi, %rax, 8), %xmm1   # x[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi, %rax, 8)

    movsd   (%r8, %rax, 8), %xmm0    # q[i]
    mulsd   %xmm2, %xmm0             # alpha*q[i]
    movsd   (%rdi, %rax, 8), %xmm1   # r[i]
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi, %rax, 8)

    incq    %rax
    jmp     upd_loop
upd_done:

    # rr_new = dot(n, r, r)
    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, %xmm3        # rr_new in xmm3

    # beta = rr_new / rr
    movsd   88(%rsp), %xmm4     # rr
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5        # beta = rr_new/rr

    movsd   %xmm3, 88(%rsp)     # rr = rr_new

    # p[i] = r[i] + beta*p[i]
    movq    56(%rsp), %rcx
    xorq    %rax, %rax
    movq    64(%rsp), %rdi     # r
    movq    72(%rsp), %rsi     # p
pbeta_loop:
    cmpq    %rcx, %rax
    jge     pbeta_done
    movsd   (%rsi, %rax, 8), %xmm0   # p[i]
    mulsd   %xmm5, %xmm0             # beta*p[i]
    movsd   (%rdi, %rax, 8), %xmm1   # r[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi, %rax, 8)
    incq    %rax
    jmp     pbeta_loop
pbeta_done:

    incq    96(%rsp)
    jmp     iter_loop

iter_done:
    movsd   88(%rsp), %xmm0
    add     $160, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# -----------------------------------------------------------------
# apply_fn: void apply(long nx, long ny, long nz, const double *u, double *v)
# rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
# -----------------------------------------------------------------
apply_fn:
    sub     $56, %rsp
    movq    %rdi, 0(%rsp)   # nx
    movq    %rsi, 8(%rsp)   # ny
    movq    %rdx, 16(%rsp)  # nz
    movq    %rcx, 24(%rsp)  # u
    movq    %r8,  32(%rsp)  # v
    # ny*nz
    movq    8(%rsp), %rax
    imulq   16(%rsp), %rax
    movq    %rax, 40(%rsp)  # nynz
    movq    $0, 48(%rsp)    # i

apply_i_loop:
    movq    48(%rsp), %rax
    cmpq    0(%rsp), %rax
    jge     apply_i_done
    xorq    %r9, %r9        # j = 0
apply_j_loop:
    cmpq    8(%rsp), %r9
    jge     apply_j_done
    xorq    %r10, %r10      # k = 0
apply_k_loop:
    cmpq    16(%rsp), %r10
    jge     apply_k_done

    # c = (i*ny + j)*nz + k
    movq    48(%rsp), %rax
    imulq   8(%rsp), %rax
    addq    %r9, %rax
    imulq   16(%rsp), %rax
    addq    %r10, %rax      # rax = c

    movq    24(%rsp), %r11  # u base
    movsd   (%r11, %rax, 8), %xmm0
    movsd   const_6_0(%rip), %xmm1
    mulsd   %xmm1, %xmm0    # s = 6*u[c]

    # if i > 0: s -= u[c - nynz]
    movq    48(%rsp), %rcx
    testq   %rcx, %rcx
    jle     skip_im
    movq    40(%rsp), %rcx
    movq    %rax, %rbx
    subq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_im:
    # if i < nx-1: s -= u[c + nynz]
    movq    48(%rsp), %rcx
    movq    0(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %rcx
    jge     skip_ip
    movq    40(%rsp), %rcx
    movq    %rax, %rbx
    addq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_ip:
    # if j > 0: s -= u[c - nz]
    testq   %r9, %r9
    jle     skip_jm
    movq    16(%rsp), %rcx
    movq    %rax, %rbx
    subq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_jm:
    # if j < ny-1: s -= u[c + nz]
    movq    8(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %r9
    jge     skip_jp
    movq    16(%rsp), %rcx
    movq    %rax, %rbx
    addq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_jp:
    # if k > 0: s -= u[c - 1]
    testq   %r10, %r10
    jle     skip_km
    movq    %rax, %rbx
    decq    %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_km:
    # if k < nz-1: s -= u[c+1]
    movq    16(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %r10
    jge     skip_kp
    movq    %rax, %rbx
    incq    %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
skip_kp:
    movq    32(%rsp), %r11  # v base
    movsd   %xmm0, (%r11, %rax, 8)

    incq    %r10
    jmp     apply_k_loop
apply_k_done:
    incq    %r9
    jmp     apply_j_loop
apply_j_done:
    incq    48(%rsp)
    jmp     apply_i_loop
apply_i_done:
    add     $56, %rsp
    ret

# -----------------------------------------------------------------
# dot_fn: double dot(long n, const double *a, const double *b)
# rdi=n, rsi=a, rdx=b  -> returns xmm0
# -----------------------------------------------------------------
dot_fn:
    xorpd   %xmm0, %xmm0
    movq    %rdi, %rcx
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rcx, %r8
    shrq    $2, %r8          # n/4
    xorq    %r9, %r9         # idx = 0
dot_vec_loop:
    cmpq    %r8, %r9
    jge     dot_vec_done
    movq    %r9, %r10
    shlq    $2, %r10         # idx*4
    vmovupd (%rsi, %r10, 8), %ymm2
    vmovupd (%rdx, %r10, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    incq    %r9
    jmp     dot_vec_loop
dot_vec_done:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    movapd  %xmm1, %xmm4
    unpckhpd %xmm4, %xmm4
    addsd   %xmm4, %xmm1
    movapd  %xmm1, %xmm0

    # remainder index start
    movq    %r8, %rax
    shlq    $2, %rax          # rax = (n/4)*4
dot_rem_loop:
    cmpq    %rcx, %rax
    jge     dot_rem_done
    movsd   (%rsi, %rax, 8), %xmm2
    movsd   (%rdx, %rax, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    jmp     dot_rem_loop
dot_rem_done:
    vzeroupper
    ret

.section .rodata
.align 8
const_6_0:
    .double 6.0

.size cg, .-cg
