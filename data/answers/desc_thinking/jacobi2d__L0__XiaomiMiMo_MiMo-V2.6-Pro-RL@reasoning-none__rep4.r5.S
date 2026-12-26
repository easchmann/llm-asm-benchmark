    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B);
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    // Build constant 0.2 without a literal in .rodata:
    //   0.2' = 0x3FC999999999999A is produced exactly as 1.0/5.0
    // Computed at runtime to avoid needing a .rodata section in this file.
    movabsq $0x4014000000000000, %rax    // 5.0
    vmovq   %rax, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm0        // [5.0, 5.0]
    vmovdqa %xmm0, %xmm1                 // keep [5.0, 5.0]
    vcvtpd2ps %xmm0, %xmm2               // [5.0f, 5.0f]
    vcvtps2pd %xmm2, %ymm3               // [5.0, 5.0, 5.0, 5.0]
    vcvtps2pd %xmm2, %xmm2               // [5.0, 5.0] (2 lanes)
    // 1.0
    movabsq $0x3FF0000000000000, %rax
    vmovq   %rax, %xmm4
    vunpcklpd %xmm4, %xmm4, %xmm4        // [1.0, 1.0]
    vmovdqa %xmm4, %ymm5
    vinsertf128 $1, %xmm4, %ymm5, %ymm5  // [1.0 x4]

    vdivpd  %xmm2, %xmm4, %xmm14         // xmm14 = [0.2, 0.2]
    vdivpd  %ymm3, %ymm5, %ymm15         // ymm15 = [0.2 x4]

    // main state
    movq    %rdi, %rbp                   // tsteps counter
    leaq    (,%rsi,8), %r10              // rowstride bytes = 8*n

    movq    %rdx, %r8                    // m1 = A
    movq    %rcx, %r9                    // m2 = B

.Ltime_loop:
    // pass1: src = m1 (r8), dst = m2 (r9)
    movq    %r8, %rdi
    movq    %r9, %rsi
    call    .Lpass

    // pass2: src = m2 (r9), dst = m1 (r8)
    movq    %r9, %rdi
    movq    %r8, %rsi
    call    .Lpass

    // swap m1, m2
    movq    %r8, %rax
    movq    %r9, %r8
    movq    %rax, %r9

    decq    %rbp
    jnz     .Ltime_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

// ---------------------------------------------------------------------------
// .Lpass: one stencil sweep.  rdi = src, rsi = dst.
// Uses r10 = rowstride bytes (8*n), ymm15/xmm14 = 0.2.
// Callee-saved registers are preserved by the caller (.Ltime_loop) except
// those described below. This subroutine is called via `call` so it keeps
// its own state on registers; it clobbers only caller-saved regs
// (rax,rcx,rdx,rsi,rdi,r8..r11) plus uses rbx, r12..r15 which it restores.
// ---------------------------------------------------------------------------
.Lpass:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // compute n from rowstride: n = rowstride / 8
    movq    %r10, %rcx
    sarq    $3, %rcx            // rcx = n

    // i exclusive limit = n-1
    leaq    -1(%rcx), %r11      // r11 = n-1 (i limit exclusive)

    // vector max j = n-5 (inclusive), so if n-5 < 1 skip vector part
    leaq    -5(%rcx), %r12      // r12 = n-5
    // tail max j = n-2 (inclusive)
    leaq    -2(%rcx), %r13      // r13 = n-2 (tail j limit inclusive)

    // pointers:
    leaq    8(%rdi,%r10), %r14  // src_cur at (1,1)
    movq    %r14, %r15
    subq    %r10, %r15          // src_up at (0,1)
    leaq    (%r14,%r10), %rax   // src_dn at (2,1)
    movq    %rax, %rbx          // src_dn in rbx
    leaq    8(%rsi,%r10), %rbp  // dst_cur at (1,1)

    movq    $1, %rdi            // i = 1

.Li_loop:
    cmpq    %r11, %rdi
    jge     .Lpass_done

    movq    %r14, %rcx          // src_cur[j] at j=1
    movq    %r15, %rdx          // src_up[j] at j=1
    movq    %rbx, %rsi          // src_dn[j] at j=1
    movq    %rbp, %r8           // dst_cur[j] at j=1

    movq    $1, %r9             // j = 1

.Lj_vec:
    cmpq    %r12, %r9
    jg      .Lj_vec_done

    vmovupd (%rcx), %ymm0       // cur[j..j+3]
    vmovupd -8(%rcx), %ymm1     // cur[j-1..j+2]
    vmovupd 8(%rcx), %ymm2      // cur[j+1..j+4]
    vmovupd (%rdx), %ymm3       // up[j..]
    vmovupd (%rsi), %ymm4       // down[j..]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)

    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %r8
    addq    $4, %r9
    jmp     .Lj_vec

.Lj_vec_done:
.Lj_tail:
    cmpq    %r13, %r9
    jg      .Lj_tail_done

    movsd   (%rcx), %xmm0
    addsd   -8(%rcx), %xmm0
    addsd   8(%rcx), %xmm0
    addsd   (%rdx), %xmm0
    addsd   (%rsi), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %r8
    incq    %r9
    jmp     .Lj_tail

.Lj_tail_done:
    // roll row pointers
    movq    %r14, %r15          // src_up  = old src_cur
    movq    %rbx, %r14          // src_cur = old src_dn
    addq    %r10, %rbx          // src_dn += rowstride
    addq    %r10, %rbp          // dst_cur += rowstride

    incq    %rdi
    jmp     .Li_loop

.Lpass_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
