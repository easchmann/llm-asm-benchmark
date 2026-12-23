# ---------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# 1-D Jacobi / 3-point stencil over the interior points 1 .. n-2:
#
#     repeat tsteps times:
#         for i = 1 .. n-2:   B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#         for i = 1 .. n-2:   A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# Elements A[0], A[n-1], B[0], B[n-1] are never written (fixed boundaries).
#
# x86-64 Linux, System V ABI, GNU as, AT&T syntax.
# AVX (256-bit) vector main loop + scalar remainder loop.
# Each element is evaluated as ((x[i-1] + x[i]) + x[i+1]) / 3.0 using real
# IEEE division, exactly the order of the scalar C expression, so results
# match a straightforward scalar implementation bit for bit.
# Leaf function: calls nothing.  Uses only SSE2/AVX-class (VEX) instructions.
#
# Register map:
#   rdi=tsteps  rsi=n  rdx=A  rcx=B        (arguments)
#   rbx = timestep counter       (callee-saved)
#   rbp = n                      (callee-saved)
#   r14 = A,     r15 = B         (callee-saved)
#   r8  = src,   r9  = dst       (swapped once per pass)
#   r10 = pass parity (0: A->B, 1: B->A)
#   r12 = loop byte offset, rax/rcx/rdx/rsi/rdi = scratch
#   ymm15 = {3.0,3.0,3.0,3.0}    (caller-saved, never written after setup)
# ---------------------------------------------------------------------------

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r14
        push    %r15

        vmovupd .Lthree(%rip), %ymm15   # ymm15 = {3.0, 3.0, 3.0, 3.0}

        mov     %rdi, %rbx              # rbx = tsteps
        mov     %rsi, %rbp              # rbp = n
        mov     %rdx, %r14              # r14 = A
        mov     %rcx, %r15              # r15 = B

        test    %rbx, %rbx
        je      .Ldone                  # defensive: tsteps == 0
        cmp     $3, %rbp
        jl      .Ldone                  # defensive: n < 3 (no interior points)

.Ltimestep:                             # ---- one time step = two passes ----
        mov     %r14, %r8               # r8 = src (pass starts with A)
        mov     %r15, %r9               # r9 = dst (pass starts with B)
        xor     %r10d, %r10d            # pass parity = 0

.Lpass:                                 # ---- dst[i] = avg3(src[i-1..i+1]) ----
        lea     -2(%rbp), %rcx          # rcx = m = n - 2 interior points
        and     $-4, %rcx               # rcx = nb = m & ~3  (vector part)
        shl     $3, %rcx                # rcx = nb in bytes
        xor     %r12d, %r12d            # r12 = j, byte offset into src

        .p2align 5
.Lvec:
        vmovupd (%r8,%r12), %ymm0                # [ src[j] .. src[j+3] ]
        vaddpd  8(%r8,%r12), %ymm0, %ymm3        # lane k:  src[j+k] + src[j+k+1]
        vaddpd  16(%r8,%r12), %ymm3, %ymm3       # lane k: + src[j+k+2]
        vdivpd  %ymm15, %ymm3, %ymm3             # lane k: / 3.0
        vmovupd %ymm3, 8(%r9,%r12)               # store dst[j+1 .. j+4]
        add     $32, %r12
        cmp     %rcx, %r12
        jb      .Lvec

        # Scalar remainder: interior indices i = nb+1 .. n-2  (0..3 elements)
        lea     -2(%rbp), %rdx          # rdx = m (last interior index)
        shr     $3, %rcx                # rcx = nb (elements)
        lea     1(%rcx), %rdi           # rdi = i = nb + 1
.Ltail:
        cmp     %rdx, %rdi
        jg      .Lpass_done
        vmovsd  -8(%r8,%rdi,8), %xmm0   # src[i-1]
        vaddsd  (%r8,%rdi,8), %xmm0, %xmm0      # + src[i]
        vaddsd  8(%r8,%rdi,8), %xmm0, %xmm0     # + src[i+1]
        vdivsd  %xmm15, %xmm0, %xmm0            # / 3.0
        vmovsd  %xmm0, (%r9,%rdi,8)             # dst[i]
        inc     %rdi
        jmp     .Ltail

.Lpass_done:
        xchg    %r8, %r9                # swap src <-> dst for second pass
        xor     $1, %r10d
        jne     .Lpass                  # second pass: B -> A

        dec     %rbx
        jne     .Ltimestep              # next time step

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r12
        pop     %rbp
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
