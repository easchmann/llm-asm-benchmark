/*
 * jacobi2d(long tsteps, long n, double *A, double *B)  --  x86-64, GNU AS, AT&T syntax
 *
 * System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Two sweeps per timestep: B <- stencil(A), then A <- stencil(B).
 * Interior elements only (1 <= i,j <= n-2); borders of both A and B are
 * never written.  A and B are assumed non-overlapping (as stated).
 *
 * Strategy (n runtime values, nothing assumed):
 *   m = n-2 = number of interior columns, processed with contiguous SIMD
 *   windows whose 8-byte lanes stay strictly inside the interior:
 *     - m % 4 == 0 : 4-lane (256-bit ymm) vector sweeps; every lane is an
 *                    interior element for every vector -> plain unmasked
 *                    32-byte loads/stores.
 *     - m % 2 == 0 : 2-lane (128-bit xmm) sweeps, same guarantee.
 *     - m odd >= 5 : 2-lane sweeps over columns 1..m-1, plus one scalar
 *                    update of column m per row.
 *     - else (m = 1 or 3) : plain scalar sweep.
 *   All loads/stores are unaligned (vmovupd/vmovsd).  The widest read is at
 *   absolute element index (n-1)*n + m = n^2 - 2, so no access ever goes
 *   past the end of either array; boundary columns/rows are only read,
 *   never written.  Addition order matches the C expression
 *   0.2*(c + l + r + u + d) exactly.
 */
        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbp                    # callee-saved regs used below
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r10              # r10 = psrc (starts as A)
        movq    %rcx, %r11              # r11 = pdst (starts as B)
        leaq    (%rdi,%rdi,1), %r12     # r12 = 2*tsteps half-steps
        movq    %rsi, %r15              # r15 = 8*n (row stride in bytes)
        shlq    $3, %r15
        movq    %r15, %rbp              # rbp = -8*n (for "up" accesses)
        negq    %rbp

/* ---- classify m = n-2 into a sweep flavor ---- */
        movl    %esi, %eax
        subl    $2, %eax                # eax = m
        xorl    %r13d, %r13d            # default: 0 = scalar
        testl   $3, %eax
        jz      .Lcls_vec4              # m % 4 == 0 (and m != 0, so m >= 4)
        testl   $1, %eax
        jz      .Lcls_half              # m even, m % 4 != 0  (m >= 2)
        cmpl    $5, %eax
        jl      .Lcls_done              # m == 1 or 3 -> scalar
        movl    $3, %r13d               # odd m >= 5 -> half sweep + scalar tail
        jmp     .Lcls_done
.Lcls_vec4:
        movl    $1, %r13d
        jmp     .Lcls_done
.Lcls_half:
        movl    $2, %r13d
.Lcls_done:
        vbroadcastsd .LC0(%rip), %ymm15 # ymm15/xmm15 = 0.2 broadcast
        jmp     .Ldispatch

/* ---------------- timestep/phase driver ---------------- */
/* One half-step = one full sweep psrc -> pdst, then swap A/B roles. */
.Lhalfstep:
.Ldispatch:
        cmpl    $2, %r13d
        je      .Lsweep_half
        cmpl    $3, %r13d
        je      .Lsweep_half
        cmpl    $1, %r13d
        je      .Lsweep_vec4
        jmp     .Lsweep_scalar

/* ---------------- scalar sweep (exact, any m) ---------------- */
.Lsweep_scalar:
        leaq    8(%r10,%r15,1), %rbx    # rbx = &(src[1][1])
        leaq    8(%r11,%r15,1), %r14    # r14 = &(dst[1][1])
        movl    %esi, %ecx
        subl    $2, %ecx                # rows = n-2
.Lsc_row:
        movl    %esi, %edx
        subl    $2, %edx                # per row: m elements
.Lsc_el:
        vmovsd  (%rbx), %xmm0           # c
        vmovsd  -8(%rbx), %xmm1         # left
        vmovsd  8(%rbx), %xmm2          # right
        vmovsd  (%rbx,%rbp,1), %xmm3    # up
        vmovsd  (%rbx,%r15,1), %xmm4    # down
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %rbx
        addq    $8, %r14
        subl    $1, %edx
        jnz     .Lsc_el
        addq    $16, %rbx               # skip boarder col + wrap to next row
        addq    $16, %r14
        subl    $1, %ecx
        jnz     .Lsc_row
        jmp     .Lsweep_end

/* ---------------- 4-lane (AVX, 256-bit) sweep ---------------- */
/* m % 4 == 0: all four lanes of every vector are interior elements. */
.Lsweep_vec4:
        leaq    8(%r10,%r15,1), %rbx
        leaq    8(%r11,%r15,1), %r14
        movl    %esi, %ecx
        subl    $2, %ecx
.Lv4_row:
        movl    %esi, %edx
        subl    $2, %edx
        shrl    $2, %edx                # vectors per row = m/4
.Lv4_el:
        vmovupd (%rbx), %ymm0           # centers
        vmovupd -8(%rbx), %ymm1         # left neighbors
        vmovupd 8(%rbx), %ymm2          # right neighbors
        vmovupd (%rbx,%rbp,1), %ymm3    # up neighbors
        vmovupd (%rbx,%r15,1), %ymm4    # down neighbors
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r14)
        addq    $32, %rbx
        addq    $32, %r14
        subl    $1, %edx
        jnz     .Lv4_el
        addq    $16, %rbx               # advance to next interior row
        addq    $16, %r14
        subl    $1, %ecx
        jnz     .Lv4_row
        jmp     .Lsweep_end

/* ---------------- 2-lane (SSE-width AVX) sweep ---------------- */
/* Lanes sized so pairs (2t+1, 2t+2) are interior for every half vector.
   Odd m additionally updates the single last column scalar-wise. */
.Lsweep_half:
        leaq    8(%r10,%r15,1), %rbx
        leaq    8(%r11,%r15,1), %r14
        movl    %esi, %ecx
        subl    $2, %ecx
.Lh_row:
        movl    %esi, %edx
        subl    $2, %edx
        andl    $-2, %edx               # m_eff = m & ~1
        shrl    $1, %edx                # half vectors per row
.Lh_el:
        vmovupd (%rbx), %xmm0           # centers
        vmovupd -8(%rbx), %xmm1         # left
        vmovupd 8(%rbx), %xmm2          # right
        vmovupd (%rbx,%rbp,1), %xmm3    # up
        vmovupd (%rbx,%r15,1), %xmm4    # down
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm0, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vmulpd  %xmm15, %xmm0, %xmm0
        vmovupd %xmm0, (%r14)
        addq    $16, %rbx
        addq    $16, %r14
        subl    $1, %edx
        jnz     .Lh_el
        testl   $1, %r13d
        jz      .Lh_evenrow
        /* odd m: scalar update of interior column m */
        vmovsd  (%rbx), %xmm0
        vmovsd  -8(%rbx), %xmm1
        vmovsd  8(%rbx), %xmm2
        vmovsd  (%rbx,%rbp,1), %xmm3
        vmovsd  (%rbx,%r15,1), %xmm4
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $24, %rbx
        addq    $24, %r14
        jmp     .Lh_rowend
.Lh_evenrow:
        addq    $16, %rbx
        addq    $16, %r14
.Lh_rowend:
        subl    $1, %ecx
        jnz     .Lh_row
        jmp     .Lsweep_end

/* ---------------- swap src/dst roles, next half-step ---------------- */
.Lsweep_end:
        movq    %r10, %rax
        movq    %r11, %r10
        movq    %rax, %r11
        subq    $1, %r12
        jnz     .Lhalfstep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.2
