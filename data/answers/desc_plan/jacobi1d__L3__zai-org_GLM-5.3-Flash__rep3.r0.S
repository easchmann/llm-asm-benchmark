# jacobi1d - Jacobi 1-D stencil, GNU as, AT&T syntax, System V x86-64
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# For each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)   for i = 1..n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)   for i = 1..n-2
# Elements 0 and n-1 of both arrays are never written.
#
# Main loop: AVX (256-bit), tail: SSE2.  No AVX-512, no calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    # ---- pass-body macro: one full interior pass -----------------------
    #   rdx = source base, rcx = destination base, rsi = n
    #   rax = source running pointer
    #   r8  = destination running pointer (starts at dst + 8)
    #   r10 = number of 4-element vector groups
    #   r11 = leftover scalar elements
    #   xmm0 = 1/3 broadcast in both lanes, xmm1 = 1/3 scalar copy
    .macro  PASS_BODY
        mov     rax, rdx                 # source running pointer
        lea     r8, 8(%rcx)              # first store target: dst[1]
        lea     r10, -2(%rsi)            # m = n - 2  (interior count)
        mov     r11, r10
        and     r10, -4                  # full = m & ~3
        shr     r10, 2                   # vcnt = number of vector groups
        and     r11, 3                   # tail = m & 3
        test    r10, r10
        jz      .Lskipv\@                # guard the do-while loop
    .Lvec\@:
        vmovupd ymm2, (%rax)             # S[4k .. 4k+3]
        vmovupd ymm3, 8(%rax)            # S[4k+1 .. 4k+4]
        vaddpd  ymm2, ymm2, ymm3
        vmovupd ymm4, 16(%rax)           # S[4k+2 .. 4k+5]
        vaddpd  ymm2, ymm2, ymm4
        vmulpd  ymm2, ymm2, ymm0         # * (1/3) in all four lanes
        vmovupd (%r8), ymm2              # D[4k+1 .. 4k+4]
        add     rax, 32
        add     r8, 32
        dec     r10
        jnz     .Lvec\@
    .Lskipv\@:
        test    r11, r11
        jz      .Lskips\@                # scalar tail may be empty
    .Lsca\@:
        movsd   xmm2, (%rax)             # S[i-1]
        addsd   xmm2, 8(%rax)            # S[i]
        addsd   xmm2, 16(%rax)           # S[i+1]
        mulsd   xmm2, xmm1               # * (1/3)
        movsd   (%r8), xmm2              # D[i]
        add     rax, 8
        add     r8, 8
        dec     r11
        jnz     .Lsca\@
    .Lskips\@:
    .endm

    .section .rodata
    .align 8
.LC0:                                   # 1.0/3.0 as a double
    .quad   0x3FD5555555555555

    .text
jacobi1d:
    # xmm0: ymm0 has 1/3 in both 64-bit lanes (rip-relative load, AVX only)
    vmovddup  ymm0, .LC0(%rip)
    movapd    xmm1, xmm0                # scalar copy of 1/3 for the tail

    # register map (argument registers reused as working registers):
    #   rdi : time-step counter
    #   rsi : n, kept unmodified for the whole function
    #   rdx / rcx : source / destination base for the current pass
    #   rax, r8, r10, r11, xmm0..xmm4 : per plan
.Ltime:
    PASS_BODY                        # pass 1: A -> B   (rdx = A, rcx = B)
    xchg    rdx, rcx                 # swap roles
    PASS_BODY                       # pass 2: B -> A   (now reads B, writes A)
    xchg    rdx, rcx                 # restore  rdx = A, rcx = B
    dec     rdi
    jnz     .Ltime                   # do-while: executes at least once

    vzeroupper                              # clear upper YMM state
    ret

    .size   jacobi1d, . - jacobi1d
