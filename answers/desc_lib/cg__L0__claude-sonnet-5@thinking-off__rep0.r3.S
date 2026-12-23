# cg.S
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)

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

    movq    216(%rsp), %rax
    movq    %rax, 48(%rsp)     # work

    movq    0(%rsp), %rax
    imulq   8(%rsp), %rax
    imulq   16(%rsp), %rax
    movq    %rax, 56(%rsp)     # n

    movq    48(%rsp), %rax
    movq    %rax, 64(%rsp)     # r
    movq    56(%rsp), %rcx
    leaq    (%rax, %rcx, 8), %rdx
    movq    %rdx, 72(%rsp)     # p
    leaq    (%rdx, %rcx, 8), %rdx
    movq    %rdx, 80(%rsp)     # q

    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    40(%rsp), %rcx
    movq    80(%rsp), %r8
    call    apply_fn

    movq    56(%rsp), %rcx
    xorq    %rax, %rax
    movq    32(%rsp), %rsi
    movq    80(%rsp), %rdx
    movq    64(%rsp), %rdi
    movq    72(%rsp), %r8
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

    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 88(%rsp)

    movq    $0, 96(%rsp)

iter_loop:
    movq    96(%rsp), %rax
    cmpq    24(%rsp), %rax
    jge     iter_done

    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    72(%rsp), %rcx
    movq    80(%rsp), %r8
    call    apply_fn

    movq    56(%rsp), %rdi
    movq    72(%rsp), %rsi
    movq    80(%rsp), %rdx
    call    dot_fn
    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 104(%rsp)

    movq    56(%rsp), %rcx
    xorq    %rax, %rax
    movq    40(%rsp), %rsi
    movq    72(%rsp), %rdx
    movq    64(%rsp), %rdi
    movq    80(%rsp), %r8
    movsd   104(%rsp), %xmm2
upd_loop:
    cmpq    %rcx, %rax
    jge     upd_done
    movsd   (%rdx, %rax, 8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rsi, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi, %rax, 8)

    movsd   (%r8, %rax, 8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rdi, %rax, 8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi, %rax, 8)

    incq    %rax
    jmp     upd_loop
upd_done:

    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, %xmm3

    movsd   88(%rsp), %xmm4
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5

    movsd   %xmm3, 88(%rsp)

    movq    56(%rsp), %rcx
    xorq    %rax, %rax
    movq    64(%rsp), %rdi
    movq    72(%rsp), %rsi
pbeta_loop:
    cmpq    %rcx, %rax
    jge     pbeta_done
    movsd   (%rsi, %rax, 8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   (%rdi, %rax, 8), %xmm1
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
.size cg, .-cg

# -----------------------------------------------------------------
# apply_fn: void apply(long nx, long ny, long nz, const double *u, double *v)
# rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
# -----------------------------------------------------------------
.type apply_fn,@function
apply_fn:
    sub     $56, %rsp
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    8(%rsp), %rax
    imulq   16(%rsp), %rax
    movq    %rax, 40(%rsp)
    movq    $0, 48(%rsp)

apply_i_loop:
    movq    48(%rsp), %rax
    cmpq    0(%rsp), %rax
    jge     apply_i_done
    xorq    %r9, %r9
apply_j_loop:
    cmpq    8(%rsp), %r9
    jge     apply_j_done
    xorq    %r10, %r10
apply_k_loop:
    cmpq    16(%rsp), %r10
    jge     apply_k_done

    movq    48(%rsp), %rax
    imulq   8(%rsp), %rax
    addq    %r9, %rax
    imulq   16(%rsp), %rax
    addq    %r10, %rax

    movq    24(%rsp), %r11
    movsd   (%r11, %rax, 8), %xmm0
    movsd   const_6_0(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movq    48(%rsp), %rcx
    testq   %rcx, %rcx
    jle     apply_skip_im
    movq    40(%rsp), %rcx
    movq    %rax, %rbx
    subq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_im:
    movq    48(%rsp), %rcx
    movq    0(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %rcx
    jge     apply_skip_ip
    movq    40(%rsp), %rcx
    movq    %rax, %rbx
    addq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_ip:
    testq   %r9, %r9
    jle     apply_skip_jm
    movq    16(%rsp), %rcx
    movq    %rax, %rbx
    subq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_jm:
    movq    8(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %r9
    jge     apply_skip_jp
    movq    16(%rsp), %rcx
    movq    %rax, %rbx
    addq    %rcx, %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_jp:
    testq   %r10, %r10
    jle     apply_skip_km
    movq    %rax, %rbx
    decq    %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_km:
    movq    16(%rsp), %rdx
    decq    %rdx
    cmpq    %rdx, %r10
    jge     apply_skip_kp
    movq    %rax, %rbx
    incq    %rbx
    movsd   (%r11, %rbx, 8), %xmm2
    subsd   %xmm2, %xmm0
apply_skip_kp:
    movq    32(%rsp), %r11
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
.size apply_fn, .-apply_fn

# -----------------------------------------------------------------
# dot_fn: double dot(long n, const double *a, const double *b)
# rdi=n, rsi=a, rdx=b  -> returns xmm0
# -----------------------------------------------------------------
.type dot_fn,@function
dot_fn:
    xorpd   %xmm0, %xmm0
    movq    %rdi, %rcx
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rcx, %r8
    shrq    $2, %r8
    xorq    %r9, %r9
dot_vec_loop:
    cmpq    %r8, %r9
    jge     dot_vec_done
    movq    %r9, %r10
    shlq    $2, %r10
    vmovupd (%rsi, %r10, 8), %ymm2
    vmovupd (%rdx, %r10, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    incq    %r9
    jmp     dot_vec_loop
dot_vec_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    movapd  %xmm1, %xmm4
    unpckhpd %xmm4, %xmm4
    addsd   %xmm4, %xmm1
    movapd  %xmm1, %xmm0

    movq    %r8, %rax
    shlq    $2, %rax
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
.size dot_fn, .-dot_fn

.section .rodata
.align 8
const_6_0:
    .double 6.0
