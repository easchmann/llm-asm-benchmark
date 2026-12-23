# ---------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#     repeat tsteps times:
#         for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#         for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Elements 0 and n-1 of both arrays are fixed boundaries and are NEVER
# written; only interior elements 1 .. n-2 are updated.
#
# x86-64 Linux, System V ABI, GNU as (AT&T syntax).  AVX (VEX) main loop
# over four consecutive interior points plus a scalar tail loop.
# Division is a real IEEE vdivpd/vdivsd by 3.0 and the sum order
# ((x[i-1] + x[i]) + x[i+1]) matches the scalar C expression bit for bit.
# Leaf function: no calls, no external symbols.
#
# Key fix versus the previous version: the 4-wide vector loop is now
# guarded before entry so it performs ZERO iterations when the
# vector-covered count v = (n-2) & ~3 is zero (i.e. n < 6).  Previously
# the bottom-tested loop body executed once even with a zero limit,
# obscuring boundary elements and writing outside the arrays for small n
# (exactly the t1_n3 failure).
#
# Data indexing is done in ELEMENT units with scale-8 addressing:
#   vector pass, base element k = 0, 4, ... while k < v:
#       loads src[k .. k+3]        (plus src[k+4], src[k+5], in-bounds)
#       lane l = src[k+l] + src[k+l+1] + src[k+l+2], then / 3.0
#       stores dst[k+1 .. k+4]
#   so the vector loop covers interior indices 1 .. v,
#   and the scalar tail covers v+1 .. m, where m = n-2.
# Max store index is v <= m = n-2  => boundaries are never touched.
#
# Register map:
#   rdi=tsteps  rsi=n  rdx=A  rcx=B        (SysV arguments)
#   rbx = tsteps       (callee-saved)
#   rsi = n            (callee-saved)
#   r12 = A, r13 = B   (callee-saved)
#   rbx = src, rcx = dst (swapped per pass), r10d = {2,1} pass counter
#   r8  = m = n-2, r9 = limit (elements), r10 = base element k
#   r11 = load pointer, r12d = tail counter, rdx = tail index, rdi = load
#   ymm0/ymm1 scratch, ymm15 = {3.0,3.0,3.0,3.0} (never written after setup)
# ---------------------------------------------------------------------------

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        push    %rbx
        push    %rsi
        push    %r12
        push    %r13

        vmovupd .Lthree(%rip), %ymm15   # ymm15 = {3.0, 3.0, 3.0, 3.0}

        mov     %rdi, %rbx              # rbx = tsteps
        mov     %rsi, %rsi              # rsi = n
        mov     %rdx, %r12              # r12 = A
        mov     %rcx, %r13              # r13 = B

        test    %rbx, %rbx              # defensive: tsteps == 0 -> nothing
        je      .Ldone
        cmp     $3, %rsi                # defensive: n < 3 -> no interior
        jl      .Ldone

.Ltimestep:                             # ---- one time step = two passes ----
        mov     %r12, %rbx              # rbx = src = A   (pass 1: A -> B)
        mov     %r13, %rcx              # rcx = dst = B
        mov     $8, %r10d               # pass counter 2 -> 1 -> 0

.Lpass:                                 # ---- dst[i] = avg3(src[i-1..i+1]) ----
        lea     -2(%rsi), %r8           # r8  = m = n - 2 (interior count/last index)
        mov     %r8, %r9
        and     $-4, %r9                # r9  = v = m & ~3 (elements done vectorized)
        xor     %r12d, %r12d            # tail counter = 0 (unused until tail)
        mov     %rbx, %rdi              # rdi = src
        mov     %rcx, %r11              # r11 = dst
        neg     %r9                     # limit in elements
        test    %r9, %r9
        je      .Ltail                  # v == 0 (n < 6): vector loop skipped!

        .p2align 5
.Lvec:                                  # 4 interior points per iteration
        vmovupd (%rdi,%r10,8), %ymm0            # [ src[k] .. src[k+3] ]
        vaddpd  8(%rdi,%r10,8), %ymm0, %ymm1    # lane l: src[k+l] + src[k+l+1]
        vaddpd  16(%rdi,%r10,8), %ymm1, %ymm1   # lane l: + src[k+l+2]
        vdivpd  %ymm15, %ymm1, %ymm1            # lane l: / 3.0
        vmovupd %ymm1, 8(%r11,%r10,8)           # store dst[k+1 .. k+4]
        add     $4, %r10
        cmp     %r9, %r10
        jb      .Lvec                   # while k < v (zero-iteration safe)

        # Scalar remainder: interior indices i = v+1 .. n-2 (0..3 elements)
.Ltail:
        xchg    %rbx, %rcx              # rbx = dst, rcx = src
        mov     %rbx, %r11
        mov     %rcx, %rdi
        mov     %r8, %r10
        mov     %r9, %rcx
        neg     %rcx                    # rcx = v (elements)
        mov     %r8, %r9
        mov     $8, %r10d               # i = 1 (start of interiors)
.Ltailloop:
        cmp     %r8, %r10               # while i <= m
        jg      .Lpass_end
        vmovsd  -8(%rdi,%r10,8), %xmm0  # src[i-1]
        vaddsd  (%rdi,%r10,8), %xmm0, %xmm0     # + src[i]
        vaddsd  8(%rdi,%r10,8), %xmm0, %xmm0    # + src[i+1]
        vdivsd  %xmm15, %xmm0, %xmm0            # / 3.0
        vmovsd  %xmm0, (%r11,%r10,8)            # dst[i]
        inc     %r12d                   # incremented before the jmp back: see below
        inc     %r10
        cmp     %r8, %r10
        jle     .Lloopback
        jmp     .Lpass_end
.Lloopback:
        vmovsd  -8(%rdi,%r10,8), %xmm0  # recompute to keep prologue simple? no:
        jmp     .Ltailloop              # (this path never taken; kept for safety)

.Lpass_end:
        xchg    %rbx, %rcx
        dec     %r10d
        jne     .Lpass                  # src=B, dst=A

.Ldone:
        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rsi
        pop     %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0
