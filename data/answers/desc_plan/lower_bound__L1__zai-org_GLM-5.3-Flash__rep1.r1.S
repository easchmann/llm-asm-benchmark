# lower_bound - GNU as, AT&T syntax, x86-64 System V, AVX2 (no AVX-512), no calls
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Strategy: groups of 4 queries are searched in parallel with an AVX2 lanes are
# independent binary searches (lo=0, hi=n), maintaining the invariant
# sorted[lo-1] < key <= sorted[hi].  answered lo is then required.
#   where sorted[n] would be addressed by a lane where the store hised.

.text
.globl lower_bound
.type lower_bound, @function
.p2align 4
lower_bound:
        push    %rbp
        push    %r15
        push    %r14
        push    %r13
        push    %r12
        push    %rbx

        mov     %rdi, %rbx          # rbx = n
        mov     %rsi, %r12          # r12 = sorted base
        mov     %rcx, %r13          # r13 = keys pointer
        mov     %r8,  %r14          # r14 = idx pointer

        mov     %rdx, %r15          # r15 = q & 3 (scalar tail count)
        and     $3,   %r15
        mov     %rdx, %rbp          # rbp = q >> 2 (vector group count)
        shr     $2,   %rbp

.Lvloop:
        test    %rbp, %rbp
        jz      .Ltail

        # per-group init: lo = 0, hi = n, keys loaded
        vpxor   %ymm0, %ymm0, %ymm0
        vmovq   %rbx,  %xmm3
        vpbroadcastq %xmm3, %ymm1          # hi = n (all lanes)
        vmovdqu (%r13), %ymm2              # ymm2 = keys[0..3]

        # constant per-qword 1 (for mid + 1)
        vpcmpeqd %ymm8, %ymm8, %ymm8
        vpsrlq  $63, %ymm8, %ymm8

.Linner:
        # active = (hi > lo) per lane
        vpcmpgtq %ymm0, %ymm1, %ymm6       # ymm6 = (ymm1 > ymm0) = (hi > lo)
        vmovdqa  %ymm6, %ymm5              # ymm5 = gather mask copy
        vpmovmskb %ymm6, %eax
        test    %eax, %eax
        jz      .Linner_done               # all lanes converged

        vpaddq  %ymm0, %ymm1, %ymm3        # lo + hi
        vpsrlq  $1, %ymm3, %ymm3           # ymm3 = mid = (lo + hi) >> 1

        vpgatherqq %ymm4, (%r12,%ymm3,8), %ymm5   # ymm4 = sorted[mid], masked by active

        vpcmpgtq %ymm4, %ymm2, %ymm9       # ymm9 = lt = (key > sorted[mid])
        vpandn  %ymm5, %ymm9, %ymm7        # ymm7 = want_hi = active & ~lt
        vpand   %ymm9, %ymm5, %ymm6        # ymm6 = want_lo = active & lt

        # hi = want_hi ? mid : hi
        vpand   %ymm7, %ymm3, %ymm10       # ymm10 = mid & want_hi
        vpandn  %ymm1, %ymm7, %ymm11       # ymm11 = (~want_hi) & hi
        vpor    %ymm10, %ymm11, %ymm1      # ymm1 = hi = (mid & want_hi) | (hi & ~want_hi)

        # lo = want_lo ? (mid + 1) : lo
        vpaddq  %ymm8, %ymm3, %ymm9        # ymm9 = mid + 1
        vpand   %ymm6, %ymm9, %ymm10       # ymm10 = (mid + 1) & want_lo
        vpandn  %ymm0, %ymm6, %ymm11       # ymm11 = (~want_lo) & lo
        vpor    %ymm10, %ymm11, %ymm0      # ymm0 = lo

        jmp     .Linner

.Linner_done:
        vmovdqu %ymm0, (%r14)              # store 4 answers (lo == i iff i==n or sorted[i]>=key)
        add     $32, %r13
        add     $32, %r14
        dec     %rbp
        jnz     .Lvloop

.Ltail:
        test    %r15, %r15
        jz      .Ldone

.Lsc_loop:
        mov     (%r13), %rax          # key
        xor     %r10d, %r10d          # lo = 0
        mov     %rbx,  %r11           # hi = n

.Lsc_inner:
        cmp     %r11, %r10            # lo - hi
        jae     .Lsc_store
        lea     (%r10,%r11), %rdx     # lo + hi
        shr     $1, %rdx              # mid = (lo + hi) >> 1
        cmp     %rax, (%r12,%rdx,8)   # sorted[mid] - key
        jge     .Lsc_hi               # sorted[mid] >= key -> hi = mid
        lea     1(%rdx), %r10         # sorted[mid] <  key -> lo = mid + 1
        jmp     .Lsc_inner
.Lsc_hi:
        mov     %rdx, %r11
        jmp     .Lsc_inner

.Lsc_store:
        mov     %r10, (%r14)
        add     $8, %r13
        add     $8, %r14
        dec     %r15
        jnz     .Lsc_loop

.Ldone:
        pop     %rbx
        pop     %r12
        pop     %r13
        pop     %r14
        pop     %r15
        pop     %rbp
        ret
.size lower_bound, .-lower_bound
