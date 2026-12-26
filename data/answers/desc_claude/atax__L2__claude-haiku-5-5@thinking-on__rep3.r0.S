    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10              # r10 = m
    mov     %rsi, %r11              # r11 = n
    mov     %rdx, %rbp              # rbp = A (base, kept for phase 3)
    mov     %rdx, %r12              # r12 = current row pointer
    mov     %rcx, %r13              # r13 = x
    mov     %r8,  %r14              # r14 = y
    mov     %r9,  %r15              # r15 = tmp

    mov     %r11, %rdx
    and     $-2, %rdx               # rdx = n rounded down to even (read-only below)

    # ---------------------------------------------------------------
    # Phase 1: tmp[i] = dot(A[i,:], x)
    # ---------------------------------------------------------------
    xor     %ebx, %ebx              # i = 0
.Lrow:
    cmp     %r10, %rbx
    jge     .Lrow_done

    xorpd   %xmm0, %xmm0            # packed accumulator
    xor     %eax, %eax              # j = 0
.Ldot2:
    cmp     %rdx, %rax
    jge     .Ldot2_done
    movupd  (%r12,%rax,8), %xmm1
    movupd  (%r13,%rax,8), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    add     $2, %rax
    jmp     .Ldot2
.Ldot2_done:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1.low = high lane
    addsd   %xmm1, %xmm0            # xmm0.low = sum of both lanes
    cmp     %r11, %rax
    jge     .Ldot_store
    movsd   (%r12,%rax,8), %xmm1    # odd tail element
    mulsd   (%r13,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
.Ldot_store:
    movsd   %xmm0, (%r15,%rbx,8)    # tmp[i] = result

    lea     (%r12,%r11,8), %r12     # advance to next row
    inc     %rbx
    jmp     .Lrow
.Lrow_done:

    # ---------------------------------------------------------------
    # Phase 2: y[j] = 0 for all j
    # ---------------------------------------------------------------
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
.Lzero2:
    cmp     %rdx, %rax
    jge     .Lzero2_done
    movupd  %xmm0, (%r14,%rax,8)
    add     $2, %rax
    jmp     .Lzero2
.Lzero2_done:
    cmp     %r11, %rax
    jge     .Lzero_end
    movsd   %xmm0, (%r14,%rax,8)
.Lzero_end:

    # ---------------------------------------------------------------
    # Phase 3: y[j] += tmp[i] * A[i,j]
    # ---------------------------------------------------------------
    mov     %rbp, %r12              # row pointer = A
    xor     %ebx, %ebx              # i = 0
.Lscat:
    cmp     %r10, %rbx
    jge     .Ldone

    movsd   (%r15,%rbx,8), %xmm3    # t = tmp[i]
    unpcklpd %xmm3, %xmm3           # broadcast t to both lanes

    xor     %eax, %eax              # j = 0
.Lax2:
    cmp     %rdx, %rax
    jge     .Lax2_done
    movupd  (%r12,%rax,8), %xmm1    # A[i,j..j+1]
    mulpd   %xmm3, %xmm1
    movupd  (%r14,%rax,8), %xmm2    # y[j..j+1]
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%r14,%rax,8)
    add     $2, %rax
    jmp     .Lax2
.Lax2_done:
    cmp     %r11, %rax
    jge     .Lscat_next
    movsd   (%r12,%rax,8), %xmm1    # odd tail element
    mulsd   %xmm3, %xmm1
    addsd   (%r14,%rax,8), %xmm1
    movsd   %xmm1, (%r14,%rax,8)
.Lscat_next:
    lea     (%r12,%r11,8), %r12     # next row
    inc     %rbx
    jmp     .Lscat

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
