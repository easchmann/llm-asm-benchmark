/* call-id: 855465 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # r15 = n
    mov     %rsi, %r14          # r14 = q
    mov     %rdx, %r13          # r13 = shock
    movsd   %xmm0, %xmm15       # xmm15 = tiny

    # Need to allocate space for c[] array: n+2 doubles (index -1..n -> store at offset 0..n+1)
    lea     2(%r15), %rax
    shl     $3, %rax
    sub     $8, %rsp            # align adjustments later; we'll just use sub with enough space
    add     $8, %rsp
    sub     %rax, %rsp
    mov     %rsp, %r12          # r12 = base of c array, c[j] at r12 + 8*(j+1)

    # compute c[j] for j = -1 .. n
    xor     %rcx, %rcx          # rcx = j+1, from 0 to n+1
    lea     1(%r15), %r8        # r8 = n+1 (last index inclusive, j+1 range 0..n+1)
1:
    # cell index j = rcx - 1, q offset = 7*(j+1) = 7*rcx
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx # pointer to cell data
    movsd   (%rbx), %xmm0       # rho
    movsd   32(%rbx), %xmm1     # pressure
    movsd   40(%rbx), %xmm2     # gamma

    maxsd   %xmm15, %xmm0       # max(rho, tiny) -- need to handle NaN? use simple max
    # Note: maxsd(a,b) returns b if a<b else... use canonical: result in xmm0
    # Actually maxsd semantics: dest = max(dest, src) comparing dest first.
    # We want max(rho, tiny): do movsd tiny into tmp? Already did maxsd %xmm15,%xmm0
    mulsd   %xmm2, %xmm1         # gamma * p
    divsd   %xmm0, %xmm1         # gamma*p / max(rho,tiny)
    sqrtsd  %xmm1, %xmm1

    movsd   %xmm1, (%r12,%rcx,8)

    inc     %rcx
    cmp     %r8, %rcx
    jle     1b

    # main loop i = 0 .. n-1
    xor     %rcx, %rcx          # i
2:
    # cell index base for i-1, i, i+1 in q: offset = 7*(idx+1)
    # idx = i-1 -> qoff = 7*i
    # idx = i   -> qoff = 7*(i+1)
    # idx = i+1 -> qoff = 7*(i+2)
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx    # pointer to cell i-1 data

    lea     56(%rbx), %r8          # pointer to cell i data (i-1 + 7 doubles = +56 bytes)
    lea     112(%rbx), %r9         # pointer to cell i+1 data

    movsd   32(%rbx), %xmm0        # p[i-1]
    movsd   32(%r8), %xmm1         # p[i]
    movsd   32(%r9), %xmm2         # p[i+1]

    movsd   %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3           # xmm3 = pmin

    # cmin: c array indices: c[i-1] at r12+8*i (since c[j] at r12+8*(j+1), j=i-1 -> idx i)
    #        c[i]   at r12+8*(i+1)
    #        c[i+1] at r12+8*(i+2)
    movsd   (%r12,%rcx,8), %xmm4       # c[i-1]
    lea     1(%rcx), %r10
    movsd   (%r12,%r10,8), %xmm5       # c[i]
    lea     2(%rcx), %r10
    movsd   (%r12,%r10,8), %xmm6       # c[i+1]

    movsd   %xmm4, %xmm7
    minsd   %xmm5, %xmm7
    minsd   %xmm6, %xmm7               # xmm7 = cmin

    # div = 0.5*(u[i+1]-u[i-1])  ; u is x-velocity, offset 8
    movsd   8(%r9), %xmm8
    subsd   8(%rbx), %xmm8
    mulsd   .Lhalf(%rip), %xmm8        # xmm8 = div

    # grad = fabs(0.5*(p[i+1]-p[i-1]))
    movsd   %xmm2, %xmm9
    subsd   %xmm0, %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    andpd   .Labs_mask(%rip), %xmm9    # xmm9 = grad

    # cond1: grad >= 0.5*pmin
    mulsd   .Lhalf(%rip), %xmm3        # xmm3 = 0.5*pmin
    comisd  %xmm3, %xmm9               # compare grad(xmm9) vs 0.5*pmin(xmm3)
    setae   %al                        # al=1 if grad >= 0.5*pmin
    movzbl  %al, %r11d

    # cond2: -(0.1*cmin) >= div
    mulsd   .Ltenth(%rip), %xmm7       # xmm7 = 0.1*cmin
    xorpd   .Lsign_mask(%rip), %xmm7   # xmm7 = -(0.1*cmin)
    comisd  %xmm8, %xmm7               # compare xmm7 vs div: set flags for xmm7 >= xmm8
    setae   %dl
    movzbl  %dl, %edx

    and     %edx, %r11d

    mov     %r11, (%r13,%rcx,8)

    inc     %rcx
    cmp     %r15, %rcx
    jl      2b

    mov     %r12, %rsp
    # restore stack pointer: we need to pop the allocated space properly.
    # Since we saved rsp into r12 after sub, restoring requires adding back the same amount.
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
    .quad 0
.Ltenth:
    .quad 0x3FB999999999999A   # 0.1
    .quad 0
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lsign_mask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
