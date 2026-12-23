# jacobi1d -- 3-point Jacobi stencil, tsteps iterations.
# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
# GNU assembler, AT&T syntax. Uses AVX (256-bit) + scalar SSE2.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14                    # entry rsp%16==8; after 5 pushes rsp%16==0

    mov     %rdx, %rbx              # rbx = A
    mov     %rcx, %rbp              # rbp = B
    mov     %rdi, %r12              # r12 = tsteps
    lea     -2(%rsi), %r13          # r13 = m = n - 2 (interior element count)

    # xmm15 = 1.0/3.0 computed with an exact IEEE divide, then
    # broadcast into ymm15 and valid for the whole function (no calls).
    vdivsd  .Lthree(%rip), .Lone(%rip), %xmm15
    vmovq   %xmm15, %rax
    vmovq   %rax, %xmm15
    vpbroadcastq %xmm15, %ymm15     # ymm15 = 1/3 in all four lanes

.Ltstep:                            # ---- one time step = two passes ----
    mov     $2, %r10d               # pass counter

.Lpass:
    # ---- vector part: i = 1 .. 4*(m>>2), 4 doubles per iteration ----
    mov     %r13, %rcx
    shr     $2, %rcx                # v = m >> 2
    mov     $8, %r14                # r14 = byte offset of element i = 1
    test    %rcx, %rcx
    jz      .Ltail
.Lvec:
    vmovupd -8(%rbx,%r14), %ymm0        # S[i-1..i+2]
    vaddpd  (%rbx,%r14), %ymm0, %ymm0   # + S[i..i+3]
    vaddpd  8(%rbx,%r14), %ymm0, %ymm0  # + S[i+1..i+4]
    vmulpd  %ymm15, %ymm0, %ymm0        # * (1/3)
    vmovupd %ymm0, (%rbp,%r14)          # D[i..i+3]
    add     $32, %r14
    dec     %rcx
    jnz     .Lvec

    # ---- scalar tail: i = 4*(m>>2)+1 .. m, exactly m & 3 iterations ----
    # r14 already equals 8 + 32*v both when the vector loop ran and when
    # it was skipped (v == 0 -> r14 == 8).
.Ltail:
    mov     %r13, %rcx
    and     $3, %rcx                # rcx = m & 3
    jz      .Ldone
.Lscal:
    movsd   -8(%rbx,%r14), %xmm0    # S[i-1]
    addsd   (%rbx,%r14), %xmm0      # + S[i]
    addsd   8(%rbx,%r14), %xmm0     # + S[i+1]
    mulsd   %xmm15, %xmm0           # * (1/3)
    movsd   %xmm0, (%rbp,%r14)      # D[i]
    add     $8, %r14
    dec     %rcx
    jnz     .Lscal

.Ldone:
    xchg    %rbx, %rbp              # swap source/destination for next pass
    dec     %r10d                   # two passes per time step; after the
    jnz     .Lpass                  # second one rbx/rbp are restored

    dec     %r12
    jnz     .Ltstep

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lone:
    .double 1.0
.Lthree:
    .double 3.0
