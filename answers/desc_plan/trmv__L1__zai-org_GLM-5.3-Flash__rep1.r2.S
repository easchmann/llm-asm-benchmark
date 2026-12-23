# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j];  L row-major, lower triangle only.
        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # rbx = n, r12 = L row base, r13 = x, r14 = y, r9 = row stride in bytes
        mov     %rdi, %rbx
        mov     %rsi, %r12
        mov     %rdx, %r13
        mov     %rcx, %r14
        imul    $8, %rdi, %r9           # r9 = n * 8 (row stride of L)
        xor     %r15, %r15              # r15 = i = 0

.Lrowloop:
        # --- zero accumulators for this row ---
        vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator
        vpxor   %xmm1, %xmm1, %xmm1     # scalar accumulator (tail)

        # rcx = ((m*8) & ~31) = vector body bytes, rdx = m*8 total bytes, m = i+1
        lea     1(%r15), %rdx
        mov     %rdx, %rcx
        shl     $3, %rcx                # rcx = m * 8
        and     $-32, %rcx              # rcx = (m & ~3) * 8
        shl     $3, %rdx                # rdx = m * 8 (total bytes for this row)

        # --- vector loop: 4 doubles at a time (zero-trip guarded) ---
        xor     %rax, %rax              # rax = byte offset j*8
        test    %rcx, %rcx
        jz      .Ltailentry
.Lvecloop:
        vmovupd (%r12,%rax), %ymm2
        vmulpd  (%r13,%rax), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %rax
        cmp     %rcx, %rax
        jb      .Lvecloop

        # --- scalar tail loop: up to 3 doubles, offsets mvec*8 .. m*8-8 ---
.Ltailentry:
        cmp     %rdx, %rax
        jae     .Ltaildone
.Ltailloop:
        vmovsd  (%r12,%rax), %xmm2
        vmulsd  (%r13,%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        add     $8, %rax
        cmp     %rdx, %rax              # rdx = m * 8 (total bytes for this row)
        jb      .Ltailloop
.Ltaildone:
        # --- horizontal reduction of ymm0, add scalar tail, store y[i] ---
        vextractf128 $1, %ymm0, %xmm2   # xmm2 = [v2, v3]
        vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [v0+v2, v1+v3]
        vpermilpd $1, %xmm0, %xmm2      # xmm2 = [v1+v3, v0+v2]
        vaddsd  %xmm2, %xmm0, %xmm0     # (v0+v2) + (v1+v3)
        vaddsd  %xmm1, %xmm0, %xmm0     # += scalar tail
        vmovsd  %xmm0, (%r14)

        # --- advance row pointer, y pointer, row index ---
        add     %r9, %r12
        add     $8, %r14
        inc     %r15
        cmp     %rbx, %r15
        jb      .Lrowloop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   trmv, .-trmv
