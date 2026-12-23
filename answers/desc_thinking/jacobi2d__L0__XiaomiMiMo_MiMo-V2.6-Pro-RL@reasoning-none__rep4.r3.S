    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B);
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Locals:
    //   (%rsp)     = tsteps
    //   8(%rsp)    = n
    //   16(%rsp)   = A
    //   24(%rsp)   = B
    //   32(%rsp)   = 0.2 byte pattern
    subq    $40, %rsp

    movq    %rdi, (%rsp)        // tsteps
    movq    %rsi, 8(%rsp)       // n
    movq    %rdx, 16(%rsp)      // A
    movq    %rcx, 24(%rsp)      // B

    movabsq $0x3FC999999999999A, %rax
    movq    %rax, 32(%rsp)

    // broadcast 0.2 into ymm15 (4 doubles) and xmm14 (2 doubles)
    vbroadcastsd 32(%rsp), %ymm15
    vmovq       32(%rsp), %xmm14
    vunpcklpd   %xmm14, %xmm14, %xmm14   // xmm14 = [0.2, 0.2]

.Ltime_loop:
    cmpq    $0, (%rsp)
    jle     .Ldone

    // pass 1: A -> B
    movq    16(%rsp), %r14      // src = A
    movq    24(%rsp), %r15      // dst = B
    call    .Lpass

    // pass 2: B -> A
    movq    24(%rsp), %r14      // src = B
    movq    16(%rsp), %r15      // dst = A
    call    .Lpass

    decq    (%rsp)
    jmp     .Ltime_loop

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

// ---------------------------------------------------------------------------
// .Lpass: one stencil sweep.  r14 = src, r15 = dst.
// Local frame of jacobi2d is at original rsp; after 3 pushes (24 bytes) inside
// .Lpass, offset to 8(%local) is 24 + 8 = 32 from current %rsp.
// ---------------------------------------------------------------------------
.Lpass:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    // rowstride in bytes = n*8
    movq    32(%rsp), %r8       // n (note: 3 pushes = 24 bytes, + 8 = 32)
    leaq    (,%r8,8), %r9       // r9 = rowstride = 8*n

    // i upper bound is n-1 (exclusive)
    leaq    -1(%r8), %r11       // r11 = n-1

    // j upper bound is also n-1 (exclusive)

    // Vectorized j loop: j goes from 1 to n-2, last element written is j+3 which
    // must satisfy j+3 <= n-2, i.e. j <= n-5.
    // If n-5 < 1 (n < 6), skip the vector loop.
    leaq    -5(%r8), %rcx       // rcx = n-5 (max j for vector loop when >= 1)

    movq    %r14, %rsi
    addq    %r9, %rsi           // src_cur = src + 1*rowstride
    leaq    -8(%r9), %rdx       // src_up initial delta = rowstride - 8? no...
    // Recompute pointers:
    // src_up  = src_cur - rowstride
    // src_dn  = src_cur + rowstride
    // dst_cur = dst + 1*rowstride
    movq    %rsi, %rdx
    subq    %r9, %rdx           // src_up
    movq    %rsi, %rdi
    addq    %r9, %rdi           // src_dn
    movq    %r15, %rax
    addq    %r9, %rax           // dst_cur

    movq    $1, %rbx            // i = 1

.Li_loop:
    cmpq    %r11, %rbx
    jge     .Lpass_done

    movq    $1, %r12            // j = 1

.Lj_vec:
    cmpq    %rcx, %r12
    jg      .Lj_vec_done

    movq    %r12, %r13
    shlq    $3, %r13            // offset = j * 8

    vmovupd (%rsi, %r13), %ymm0         // cur[j..j+3]
    vmovupd -8(%rsi, %r13), %ymm3       // cur[j-1..j+2]
    vmovupd 8(%rsi, %r13), %ymm4        // cur[j+1..j+4]
    vmovupd (%rdx, %r13), %ymm5         // up[j..j+3]
    vmovupd (%rdi, %r13), %ymm6         // down[j..j+3]

    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %r13)

    addq    $4, %r12
    jmp     .Lj_vec

.Lj_vec_done:
    movq    32(%rsp), %rcx
    subq    $1, %rcx            // rcx = n-1

.Lj_tail:
    cmpq    %rcx, %r12
    jge     .Lj_tail_done

    movq    %r12, %r13
    shlq    $3, %r13

    movsd   (%rsi, %r13), %xmm0
    addsd   -8(%rsi, %r13), %xmm0
    addsd   8(%rsi, %r13), %xmm0
    addsd   (%rdx, %r13), %xmm0
    addsd   (%rdi, %r13), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%rax, %r13)

    incq    %r12
    jmp     .Lj_tail

.Lj_tail_done:
    // Roll pointers to next row
    // new src_up  = old src_cur (rsi)
    // new src_cur = old src_dn  (rdi)
    // new src_dn  = old src_dn + rowstride
    // new dst_cur = old dst_cur + rowstride
    movq    %rsi, %rdx          // src_up = old src_cur
    movq    %rdi, %rsi          // src_cur = old src_dn
    addq    %r9, %rdi           // src_dn += rowstride
    addq    %r9, %rax           // dst_cur += rowstride

    incq    %rbx
    jmp     .Li_loop

.Lpass_done:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
