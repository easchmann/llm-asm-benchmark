# ----------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#   repeat tsteps times:
#       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Elements 0 and n-1 of both arrays are NEVER written (fixed boundaries).
# A and B do not overlap; n >= 3, tsteps >= 1.
#
# GNU assembler, AT&T syntax, x86-64 System V.  Leaf function, no calls.
# VEX-encoded instructions only (AVX) - no AVX-512.
#
# Structure:
#   - rbx = tsteps counter, r12 = A, r13 = B, rsi = n (never modified).
#   - Each time step runs two identical passes with src/dst exchanged
#     (pass 1: A -> B, pass 2: B -> A).  r8 = src, r9 = dst.
#   - Interior count m = n - 2 (interior indices 1 .. m).  The vector part
#     covers v = m & ~3 interior elements (indices 1 .. v) in groups of 4:
#       a group starting at i uses ymm loads of src[i-1..i+2], src[i..i+3],
#       src[i+1..i+4]; lane j of the result is (src[i-1+j] + src[i+j] +
#       src[i+1+j]) / 3.0 and is stored to dst[i+j].
#     The sum order ((x+y)+z) and a true vdivpd/vdivsd by 3.0 reproduce the
#     C expression bit for bit.
#   - 8 elements (two groups) per vector iteration; one extra lone group
#     when v is 4 mod 8; a scalar tail covers v+1 .. m (at most 3 points).
#   - All loops are guarded count-down loops that perform ZERO iterations
#     when their count is zero (no unguarded fall-in), so small n (e.g. 3)
#     is safe and no boundary element is ever touched.
#   - Max stored index is v <= m = n-2; max loaded index is n-1 (in bounds).
#
# Register map:
#   args: rdi=tsteps rsi=n rdx=A rcx=B
#   rbx = tsteps counter   rsi = n (read-only throughout)
#   r12 = A   r13 = B      (callee-saved, pushed/popped)
#   per pass: r8 = src, r9 = dst, r10 = m, r11 = v,
#             rcx = interior index i, rdx = loop counter, rax = pass counter
#   ymm2 = {3.0,3.0,3.0,3.0} (constant, never overwritten)
#   ymm0,1,3,4,5,6 = scratch
# ----------------------------------------------------------------------------

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        push    %rbx
        push    %r12
        push    %r13

        vmovupd .Lthree(%rip), %ymm2    # ymm2 = {3.0, 3.0, 3.0, 3.0}  (rsi = n, read-only)

        mov     %rdi, %rbx              # rbx = tsteps
        mov     %rdx, %r12              # r12 = A
        mov     %rcx, %r13              # r13 = B

        test    %rbx, %rbx              # defensive: tsteps == 0 -> nothing to do
        je      .Ldone
        cmp     $3, %rsi                # defensive: n < 3 -> no interior elements
        jl      .Ldone

.Ltimestep:                             # ---- one time step = two passes ----
        mov     %r12, %r8               # pass 1: src = A
        mov     %r13, %r9               #         dst = B
        mov     $2, %eax                # two passes per time step

.Lpass:                                 # dst[i] = avg3(src[i-1..i+1]) for i=1..m
        lea     -2(%rsi), %r10          # r10 = m = n - 2
        mov     %r10, %r11
        and     $-4, %r11               # r11 = v = m & ~3 (vector-covered count)
        mov     $1, %ecx                # rcx = i = first interior index

        mov     %r11, %rdx
        shr     $3, %rdx                # rdx = number of 8-wide iterations
        test    %rdx, %rdx
        jz      .Lone4                  # v < 8: no pair iterations at all

        .p2align 5
.Lvec8:                                 # 2 groups of 4 interior points each
        vmovupd -8(%r8,%rcx,8), %ymm0    # src[i-1 .. i+2]
        vmovupd (%r8,%rcx,8),  %ymm1     # src[i   .. i+3]
        vmovupd 8(%r8,%rcx,8),  %ymm3    # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0      # (src[i-1] + src[i])
        vaddpd  %ymm3, %ymm0, %ymm0      #  + src[i+1]
        vdivpd  %ymm2, %ymm0, %ymm0      #  / 3.0
        vmovupd %ymm0, (%r9,%rcx,8)      # dst[i .. i+3]

        vmovupd 24(%r8,%rcx,8), %ymm4    # src[i+3 .. i+6]
        vmovupd 32(%r8,%rcx,8), %ymm5    # src[i+4 .. i+7]
        vmovupd 40(%r8,%rcx,8), %ymm6    # src[i+5 .. i+8]
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vdivpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, 32(%r9,%rcx,8)    # dst[i+4 .. i+7]

        add     $8, %rcx                # i += 8
        dec     %rdx
        jne     .Lvec8

.Lone4:                                 # v & 4 != 0: exactly one more 4-group
        test    $4, %r11
        jz      .Ltail
        vmovupd -8(%r8,%rcx,8), %ymm0
        vaddpd  (%r8,%rcx,8), %ymm0, %ymm0
        vaddpd  8(%r8,%rcx,8), %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rcx,8)      # dst[v-3 .. v]
        add     $4, %rcx                 # now rcx = v + 1 on every path

.Ltail:                                 # scalar remainder: i = v+1 .. m (0..3 pts)
        mov     %r10, %rdx
        sub     %r11, %rdx              # rdx = m - v
        jz      .Lpass_end              # zero iterations if nothing left
.Ltailloop:
        vmovsd  -8(%r8,%rcx,8), %xmm0        # src[i-1]
        vaddsd  (%r8,%rcx,8), %xmm0, %xmm0   # + src[i]
        vaddsd  8(%r8,%rcx,8), %xmm0, %xmm0  # + src[i+1]
        vdivsd  %xmm2, %xmm0, %xmm0          # / 3.0
        vmovsd  %xmm0, (%r9,%rcx,8)          # dst[i]
        inc     %rcx
        dec     %rdx
        jne     .Ltailloop

.Lpass_end:
        xchg    %r8, %r9                # exchange src <-> dst (pass 2: B -> A)
        dec     %eax
        jne     .Lpass

        dec     %rbx                    # time step finished
        jne     .Ltimestep

.Ldone:
        vzeroupper                      # clean upper YMM halves for the caller
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   jacobi1d, .-jacobi1d

# ----------------------------------------------------------------------------
        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0
