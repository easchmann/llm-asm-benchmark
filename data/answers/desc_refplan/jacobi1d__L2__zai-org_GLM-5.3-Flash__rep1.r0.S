    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: tsteps = rdi, n = rsi, A = rdx, B = rcx
jacobi1d:
    # Number of half-steps = 2 * tsteps.  Each half-step reads from rdx
    # and writes to rcx, then the pointers are swapped, so the first
    # half-step goes A -> B and the second B -> A.
    add     rdi, rdi

    # r8 = 1 + ((n - 2) & -4): one past the last 4-element vector block
    # covering interior indices starting at 1.
    lea     r8, [rsi - 2]
    and     r8, -4
    lea     r8, [r8 + 1]

    # r9 = n - 1: exclusive end of the interior range [1, n-2].
    lea     r9, [rsi - 1]

    # ymm2 = 3.0 broadcast to four lanes.
    vbroadcastsd ymm2, [rip + .Lthree]

.Lstep:
    # --- vector part: i = 1; while (i < r8; i += 4) ---
    mov     rax, 1
.Lvec:
    cmp     rax, r8
    jae     .Lscalar
    lea     r10, [rdx + 8*rax]        # r10 = &src[i]
    vmovupd ymm0, [r10 - 8]           # src[i-1 .. i+2]
    vmovupd ymm1, [r10]               # src[i   .. i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [r10 + 8]           # src[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vdivpd  ymm0, ymm0, ymm2
    vmovupd [rcx + 8*rax], ymm0       # dst[i .. i+3]
    add     rax, 4
    jmp     .Lvec

    # --- scalar part: while (i < n - 1) ---
.Lscalar:
    cmp     rax, r9
    jae     .Lendstep
    vmovsd  xmm0, [rdx + 8*rax - 8]   # src[i-1]
    vaddsd  xmm0, xmm0, [rdx + 8*rax] # + src[i]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8] # + src[i+1]
    vdivsd  xmm0, xmm0, xmm2          # / 3.0
    vmovsd  [rcx + 8*rax], xmm0
    inc     rax
    jmp     .Lscalar

.Lendstep:
    # Swap source and destination, next half-step.
    xchg    rdx, rcx
    dec     rdi
    jnz     .Lstep

    # After 2*tsteps half-steps the pointers are back in place:
    # A and B both updated from their initial values.
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
