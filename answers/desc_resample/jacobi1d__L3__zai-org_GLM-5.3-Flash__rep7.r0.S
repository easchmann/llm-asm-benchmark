# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Performs the Jacobi 1D stencil:
#   repeat tsteps times:
#     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Elements 0 and n-1 of both arrays are left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses SSE2 only (baseline on x86-64), 2 doubles per vector iteration.
# No external calls. All sizes handled at runtime.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata.cst16, "aM", @progbits, 16
    .align  16
.Lthree:                        # packed (3.0, 3.0) for divpd,
    .quad   0x4008000000000000  # low 8 bytes also usable as scalar 3.0
    .quad   0x4008000000000000

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movapd  .Lthree(%rip), %xmm4    # packed divisor 3.0
    lea     -3(%rsi), %r10          # last index for which a full 2-lane
                                    # vector iteration fits (n-3); may be 0
    lea     -2(%rsi), %r9           # last interior index (n-2)

.Ltstep_loop:
    # ---------------- B update from A ----------------
    mov     $1, %rax                # i = 1
.Lb_vec:
    cmp     %r10, %rax
    jg      .Lb_scalar              # no room for a full pair -> scalar tail
    movupd  -8(%rdx,%rax,8), %xmm0  # A[i-1], A[i]
    movupd   (%rdx,%rax,8), %xmm1   # A[i],   A[i+1]
    addpd   %xmm1, %xmm0
    movupd  8(%rdx,%rax,8), %xmm1   # A[i+1], A[i+2]
    addpd   %xmm1, %xmm0
    divpd   %xmm4, %xmm0            # (A[i-1]+A[i]+A[i+1]) / 3 per lane
    movupd  %xmm0, (%rcx,%rax,8)     # B[i], B[i+1]
    add     $2, %rax
    jmp     .Lb_vec
.Lb_scalar:
    cmp     %r9, %rax
    jg      .Lb_done                # rax > n-2 -> B interior finished
    movsd   -8(%rdx,%rax,8), %xmm0  # A[i-1]
    addsd   (%rdx,%rax,8), %xmm0    # + A[i]
    addsd   8(%rdx,%rax,8), %xmm0   # + A[i+1]
    divsd   .Lthree(%rip), %xmm0    # / 3.0
    movsd   %xmm0, (%rcx,%rax,8)    # B[i]
    inc     %rax
    jmp     .Lb_scalar
.Lb_done:

    # ---------------- A update from B ----------------
    mov     $1, %rax                # i = 1
.La_vec:
    cmp     %r10, %rax
    jg      .La_scalar
    movupd  -8(%rcx,%rax,8), %xmm0  # B[i-1], B[i]
    movupd   (%rcx,%rax,8), %xmm1   # B[i],   B[i+1]
    addpd   %xmm1, %xmm0
    movupd  8(%rcx,%rax,8), %xmm1   # B[i+1], B[i+2]
    addpd   %xmm1, %xmm0
    divpd   %xmm4, %xmm0
    movupd  %xmm0, (%rdx,%rax,8)    # A[i], A[i+1]
    add     $2, %rax
    jmp     .La_vec
.La_scalar:
    cmp     %r9, %rax
    jg      .La_done
    movsd   -8(%rcx,%rax,8), %xmm0  # B[i-1]
    addsd   (%rcx,%rax,8), %xmm0    # + B[i]
    addsd   8(%rcx,%rax,8), %xmm0   # + B[i+1]
    divsd   .Lthree(%rip), %xmm0    # / 3.0
    movsd   %xmm0, (%rdx,%rax,8)    # A[i]
    inc     %rax
    jmp     .La_scalar
.La_done:

    dec     %rdi
    jnz     .Ltstep_loop
    ret

    .size   jacobi1d, . - jacobi1d
