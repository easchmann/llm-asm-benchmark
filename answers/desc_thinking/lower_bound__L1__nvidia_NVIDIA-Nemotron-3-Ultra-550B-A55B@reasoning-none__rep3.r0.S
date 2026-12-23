#include <immintrin.h>

.text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    je .Lreturn

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r11         # r11 = q
    movq %rcx, %r12         # r12 = keys
    movq %r8, %r13          # r13 = idx
    movq %rdi, %r14         # r14 = n
    movq %rsi, %r15         # r15 = sorted
    xorq %rbp, %rbp         # t = 0

.Louter:
    cmpq %r11, %rbp
    je .Ldone

    # load key
    movq (%r12,%rbp,8), %rdi
    # low = 0
    xorq %rax, %rax
    # high = n
    movq %r14, %rbx

.Lbin:
    cmpq %rbx, %rax
    jge .Lfound
    movq %rax, %rdx
    addq %rbx, %rdx
    shrq $1, %rdx           # mid = (low+high)/2
    movq (%r15,%rdx,8), %rsi
    cmpq %rdi, %rsi         # sorted[mid] >= key ?
    jl .Llow
    # sorted[mid] >= key => high = mid
    movq %rdx, %rbx
    jmp .Lbin
.Llow:
    # sorted[mid] < key => low = mid+1
    leaq 1(%rdx), %rax
    jmp .Lbin

.Lfound:
    movq %rax, (%r13,%rbp,8)
    incq %rbp
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
.Lreturn:
    ret

.size lower_bound, .-lower_bound
