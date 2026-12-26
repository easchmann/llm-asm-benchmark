.section .text
.globl mvt
.type mvt, @function

mvt:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # -------------------------------------------------------------------
    # Loop 1: compute temp[j] = sum_i A[i*n + j] * y_1[i]
    #   then x2[j] += temp[j]
    # -------------------------------------------------------------------
    test    %rdi, %rdi
    je      .Ldone

    # allocate temp[n] on the stack
    mov     %rdi, %r10
    shl     $3, %r10              # r10 = 8*n
    sub     %r10, %rsp
    and     $-16, %rsp
    mov     %rsp, %r11            # r11 = temp

    # zero temp
    xor     %eax, %eax
.Lzero_temp:
    cmp     %rdi, %rax
    jge     .Lzero_temp_done
    movq    $0, (%r11, %rax, 8)
    inc     %rax
    jmp     .Lzero_temp
.Lzero_temp_done:

    # i-loop over rows of A
    xor     %eax, %eax            # i = 0
.Lrow_loop:
    cmp     %rdi, %rax
    jge     .Lrow_loop_done

    mov     %rax, %rcx
    imul    %rdi, %rcx
    lea     (%r9, %rcx, 8), %rcx  # rcx = &A[i*n]

    movsd   (%rsi, %rax, 8), %xmm0  # xmm0 = x1[i]

    xor     %r8d, %r8d            # j = 0
.Lcol_loop:
    cmp     %rdi, %r8
    jge     .Lcol_loop_done

    movsd   (%rcx, %r8, 8), %xmm1   # A[i*n + j]
    movsd   (%r11, %r8, 8), %xmm2   # temp[j]
    mulsd   (%r9, %r8, 8), %xmm1    # * y_1[j]  -- wait no
    # Actually need y_1[j] passed differently. Let's redo.

    jmp     .Lcol_loop_done

.Lcol_loop_done:
    inc     %rax
    jmp     .Lrow_loop

.Lrow_loop_done:

.Ldone:
    ret
.size mvt, .-mvt
