#include <linux/unistd.h>

.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbx                    # save callee-saved RBX

    # ------------------------------------------------------------
    # Argument shuffle (System V AMD64 ABI)
    #   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p,
    #   [RSP+16] = r   (7th argument, after return addr + saved RBX)
    # ------------------------------------------------------------
    movq    %rsi, %r10              # R10 = n (outer loop limit)
    movq    %rdi, %r11              # R11 = m
    imulq   $8, %r11, %r11          # R11 = row_stride = m * 8
    movq    %rdx, %rax              # RAX = row_ptr = A
    movq    16(%rsp), %rdx          # RDX = r_ptr = r

    # ------------------------------------------------------------
    # Zero vector s (length m)
    # ------------------------------------------------------------
    xorq    %rsi, %rsi              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # YMM0 = 0
.Lzero_vec:
    cmpq    %rdi, %rsi
    jge     .Lzero_scalar
    vmovupd %ymm0, (%rcx,%rsi,8)    # store 4 zeros
    addq    $4, %rsi
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rdi, %rsi
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rsi,8)    # store 1 zero
    incq    %rsi
    jmp     .Lzero_scalar
.Lzero_done:

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rbx, %rbx              # i = 0
.Louter:
    cmpq    %r10, %rbx
    jge     .Louter_done

    # Broadcast r[i] to YMM0
    vmovsd  (%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Dot-product accumulator
    vxorpd  %ymm1, %ymm1, %ymm1

    # Inner vector loop (j = 0 .. m-1 step 4)
    xorq    %rsi, %rsi              # j = 0
.Linner_vec:
    cmpq    %rdi, %rsi
    jge     .Linner_scalar

    vmovupd (%rax,%rsi,8), %ymm2    # A[i][j:j+3]
    vmovupd (%r9,%rsi,8), %ymm3     # p[j:j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1 # acc += A * p

    vmovupd (%rcx,%rsi,8), %ymm4    # s[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm5     # A * r[i]
    vaddpd  %ymm5, %ymm4, %ymm4     # s += A * r[i]
    vmovupd %ymm4, (%rcx,%rsi,8)    # store updated s

    addq    $4, %rsi
    jmp     .Linner_vec

.Linner_scalar:
    cmpq    %rdi, %rsi
    jge     .Linner_done

    vmovsd  (%rax,%rsi,8), %xmm2
    vmovsd  (%r9,%rsi,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1

    vmovsd  (%rcx,%rsi,8), %xmm4
    vmulsd  %xmm0, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .Linner_scalar

.Linner_done:
    # Horizontal sum of YMM1 -> XMM1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store q[i]
    vmovsd  %xmm1, (%r8,%rbx,8)

    # Advance to next row
    addq    %r11, %rax              # row_ptr += row_stride
    addq    $8, %rdx                # r_ptr   += 8
    incq    %rbx                    # i++
    jmp     .Louter

.Louter_done:
    popq    %rbx
    ret

.size bicg, .-bicg
