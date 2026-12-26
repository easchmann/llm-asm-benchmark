# lower_bound: GNU as, AT&T syntax, x86-64 System V, AVX2 (no AVX-512), no calls
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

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
        vpbroadcastq %xmm3, %ymm1
        vmovdqu (%r13), %ymm2

.Linner:
        vpcmpgtq %ymm6, %ymm1, %ymm0     # active: hi > lo
        vmovdqa  %ymm6, %ymm5            # ymm5 = active mask
        vpmovmskb %ymm6, %eax
        test    %eax, %eax
        jz      .Linner_done

        vpaddq  %ymm0, %ymm1, %ymm3      # mid = (lo + hi) >> 1
        vpsrlq  $1, %ymm3, %ymm3

        vpgatherqq %ymm4, (%r12,%ymm3,8), %ymm5   # sorted[mid], masked

        vpcmpgtq %ymm9, %ymm2, %ymm4     # lt: key > sorted[mid]
        vpand   %ymm9, %ymm5, %ymm6      # want_lo  = active & lt
        vpandn  %ymm9, %ymm5, %ymm7      # want_hi  = active & ~lt

        vpblendvb %ymm7, %ymm3, %ymm1, %ymm1      # hi = mid on want_hi

        vpcmpeqd %ymm8, %ymm8, %ymm8
        vpsrlq  $63, %ymm8, %ymm8        # ones per qword
        vpaddq  %ymm8, %ymm3, %ymm9      # mid + 1
        vpblendvb %ymm6, %ymm9, %ymm0, %ymm0      # lo = mid+1 on want_lo

        jmp     .Linner

.Linner_done:
        vmovdqu %ymm0, (%r14)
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
        cmp     %r11, %r10
        jae     .Lsc_store
        lea     (%r10,%r11), %rdx
        shr     $1, %rdx              # mid = (lo + hi) >> 1
        cmp     %rax, (%r12,%rdx,8)
        jge     .Lsc_hi
        lea     1(%rdx), %r10         # sorted[mid] < key -> lo = mid + 1
        jmp     .Lsc_inner
.Lsc_hi:
        mov     %rdx, %r11            # sorted[mid] >= key -> hi = mid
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
