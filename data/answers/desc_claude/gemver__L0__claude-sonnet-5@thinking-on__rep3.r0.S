# gemver: x86-64 SysV AT&T syntax, SSE2 scalar double implementation.
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args (SysV):  rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# FP args:               xmm0=alpha, xmm1=beta
# Stack args (at entry): [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Allocate local storage for all parameters.
    sub     $96, %rsp

    # Local slot layout (offsets from rsp):
    #  0: n      8: alpha  16: beta  24: A
    # 32: u1    40: v1     48: u2    56: v2
    # 64: w     72: x      80: y     88: z

    mov     %rdi, 0(%rsp)
    movsd   %xmm0, 8(%rsp)
    movsd   %xmm1, 16(%rsp)
    mov     %rsi, 24(%rsp)
    mov     %rdx, 32(%rsp)
    mov     %rcx, 40(%rsp)
    mov     %r8,  48(%rsp)
    mov     %r9,  56(%rsp)

    # Stack args from caller are now at rsp + 96 + original_offset.
    mov     104(%rsp), %rax      # w
    mov     %rax, 64(%rsp)
    mov     112(%rsp), %rax      # x
    mov     %rax, 72(%rsp)
    mov     120(%rsp), %rax      # y
    mov     %rax, 80(%rsp)
    mov     128(%rsp), %rax      # z
    mov     %rax, 88(%rsp)

    #-------------------------------------------------------------
    # Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    #-------------------------------------------------------------
    mov     0(%rsp), %r10         # n
    xor     %rax, %rax            # i = 0
L1_i:
    cmp     %r10, %rax
    jge     L1_end

    mov     32(%rsp), %rdi        # u1
    mov     48(%rsp), %r8         # u2
    movsd   (%rdi,%rax,8), %xmm2  # u1[i]
    movsd   (%r8,%rax,8), %xmm3   # u2[i]

    mov     24(%rsp), %r11        # A base
    mov     %rax, %rdx
    imul    %r10, %rdx            # rdx = i*n
    lea     (%r11,%rdx,8), %r11   # r11 = &A[i*n]

    mov     40(%rsp), %rsi        # v1
    mov     56(%rsp), %r9         # v2
    xor     %rcx, %rcx            # j = 0
L1_j:
    cmp     %r10, %rcx
    jge     L1_j_end

    movsd   (%rsi,%rcx,8), %xmm4  # v1[j]
    movsd   (%r9,%rcx,8), %xmm5   # v2[j]
    mulsd   %xmm2, %xmm4          # u1[i]*v1[j]
    mulsd   %xmm3, %xmm5          # u2[i]*v2[j]
    addsd   %xmm5, %xmm4
    movsd   (%r11,%rcx,8), %xmm6  # A[i*n+j]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r11,%rcx,8)

    inc     %rcx
    jmp     L1_j
L1_j_end:
    inc     %rax
    jmp     L1_i
L1_end:

    #-------------------------------------------------------------
    # Loop 2: x[i] += beta * A[j*n+i] * y[j]
    #-------------------------------------------------------------
    mov     0(%rsp), %r10         # n
    movsd   16(%rsp), %xmm0       # beta
    mov     %r10, %r9
    shl     $3, %r9                # r9 = n*8 (row stride in bytes)

    xor     %rax, %rax             # i = 0
L2_i:
    cmp     %r10, %rax
    jge     L2_end

    mov     24(%rsp), %rdx          # A base
    lea     (%rdx,%rax,8), %rdx     # &A[0*n+i]
    mov     80(%rsp), %rdi          # y
    mov     72(%rsp), %rsi          # x
    movsd   (%rsi,%rax,8), %xmm1    # x[i]

    xor     %rcx, %rcx              # j = 0
L2_j:
    cmp     %r10, %rcx
    jge     L2_j_end

    movsd   (%rdx), %xmm2           # A[j*n+i]
    movsd   (%rdi,%rcx,8), %xmm3    # y[j]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    add     %r9, %rdx               # advance to next row, same column
    inc     %rcx
    jmp     L2_j
L2_j_end:
    movsd   %xmm1, (%rsi,%rax,8)    # store x[i]
    inc     %rax
    jmp     L2_i
L2_end:

    #-------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    #-------------------------------------------------------------
    mov     0(%rsp), %r10
    mov     72(%rsp), %rsi         # x
    mov     88(%rsp), %rdi         # z
    xor     %rax, %rax
L3:
    cmp     %r10, %rax
    jge     L3_end
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    jmp     L3
L3_end:

    #-------------------------------------------------------------
    # Loop 4: w[i] += alpha * A[i*n+j] * x[j]
    #-------------------------------------------------------------
    mov     0(%rsp), %r10          # n
    movsd   8(%rsp), %xmm0         # alpha
    xor     %rax, %rax             # i = 0
L4_i:
    cmp     %r10, %rax
    jge     L4_end

    mov     24(%rsp), %rdx          # A base
    mov     %rax, %r8
    imul    %r10, %r8               # i*n
    lea     (%rdx,%r8,8), %rdx      # &A[i*n]

    mov     72(%rsp), %rdi          # x
    mov     64(%rsp), %rsi          # w
    movsd   (%rsi,%rax,8), %xmm1    # w[i]

    xor     %rcx, %rcx              # j = 0
L4_j:
    cmp     %r10, %rcx
    jge     L4_j_end

    movsd   (%rdx,%rcx,8), %xmm2    # A[i*n+j]
    movsd   (%rdi,%rcx,8), %xmm3    # x[j]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    inc     %rcx
    jmp     L4_j
L4_j_end:
    movsd   %xmm1, (%rsi,%rax,8)    # store w[i]
    inc     %rax
    jmp     L4_i
L4_end:

    add     $96, %rsp
    ret

    .size gemver, .-gemver
