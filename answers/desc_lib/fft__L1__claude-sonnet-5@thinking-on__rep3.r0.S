    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#
# Direct (O(n^2)) evaluation of the sum
#   y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for 0 <= m < n/2 and w(m) = -tw[m-n/2] for n/2 <= m < n
# (w(0) = 1 when n == 1, handled as a special case since tw has no entries).
#
# Register usage (general case, n >= 2):
#   r12 = n
#   r13 = tw base pointer
#   r14 = x base pointer
#   r15 = y base pointer
#   r8  = n/2
#   r9  = k (outer loop index)
#   r10 = idx = (j*k) mod n, maintained incrementally
#   r11 = j (inner loop index)
#   rdx = moving pointer into x (x + 16*j)
#   rsi = moving pointer into y (y + 16*k)
#   rax, rcx = scratch
#   xmm0 = acc_r, xmm1 = acc_i, xmm2 = xr, xmm3 = xi, xmm4 = wr, xmm5 = wi
#   xmm6..xmm9 = temporaries

fft:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # tw
    mov     %rdx, %r14          # x
    mov     %rcx, %r15          # y

    cmp     $1, %r12
    je      .Lcopy1

    mov     %r12, %r8
    shr     $1, %r8             # half = n/2

    xor     %r9, %r9            # k = 0
    mov     %r15, %rsi          # yp = y

.Louter:
    cmp     %r12, %r9
    jge     .Ldone

    vxorpd  %xmm0, %xmm0, %xmm0   # acc_r = 0
    vxorpd  %xmm1, %xmm1, %xmm1   # acc_i = 0
    xor     %r10, %r10            # idx = 0
    mov     %r14, %rdx            # xp = x
    xor     %r11, %r11            # j = 0

.Linner:
    cmp     %r12, %r11
    jge     .Linner_done

    vmovsd  (%rdx), %xmm2          # xr
    vmovsd  8(%rdx), %xmm3         # xi

    mov     %r10, %rax             # rax = idx
    cmp     %r8, %rax
    jl      .Llower

    sub     %r8, %rax
    shl     $4, %rax
    lea     (%r13,%rax), %rcx
    vmovsd  (%rcx), %xmm4
    vmovsd  8(%rcx), %xmm5
    vxorpd  .LSIGNMASK(%rip), %xmm4, %xmm4
    vxorpd  .LSIGNMASK(%rip), %xmm5, %xmm5
    jmp     .Lwdone

.Llower:
    shl     $4, %rax
    lea     (%r13,%rax), %rcx
    vmovsd  (%rcx), %xmm4
    vmovsd  8(%rcx), %xmm5

.Lwdone:
    vmulsd  %xmm4, %xmm2, %xmm6     # xr*wr
    vmulsd  %xmm5, %xmm3, %xmm7     # xi*wi
    vsubsd  %xmm7, %xmm6, %xmm6     # real part

    vmulsd  %xmm5, %xmm2, %xmm8     # xr*wi
    vmulsd  %xmm4, %xmm3, %xmm9     # xi*wr
    vaddsd  %xmm9, %xmm8, %xmm8     # imag part

    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm1, %xmm1

    add     $16, %rdx

    add     %r9, %r10               # idx += k
    cmp     %r12, %r10
    jl      .Lnowrap
    sub     %r12, %r10
.Lnowrap:

    inc     %r11
    jmp     .Linner

.Linner_done:
    vmovsd  %xmm0, (%rsi)
    vmovsd  %xmm1, 8(%rsi)
    add     $16, %rsi

    inc     %r9
    jmp     .Louter

.Ldone:
    jmp     .Lret

.Lcopy1:
    vmovsd  (%r14), %xmm0
    vmovsd  8(%r14), %xmm1
    vmovsd  %xmm0, (%r15)
    vmovsd  %xmm1, 8(%r15)

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size fft, .-fft

    .section .rodata
    .align 16
.LSIGNMASK:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
