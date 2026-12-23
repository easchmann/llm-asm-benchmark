/* call-id: 794063 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone_all

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rsp, %rbp      /* save frame pointer after pushes */

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movsd   %xmm0, %xmm15

    leaq    2(%r12), %rax
    leaq    0(,%rax,8), %rbx
    addq    $15, %rbx
    andq    $-16, %rbx
    subq    %rbx, %rsp
    movq    %rsp, %r15

    xorq    %rcx, %rcx
    leaq    2(%r12), %r9
.Lcloop:
    cmpq    %r9, %rcx
    jge     .Lcloop_done
    movq    %rcx, %rax
    imulq   $7, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm0
    movsd   32(%rdx), %xmm1
    movsd   40(%rdx), %xmm2
    maxsd   %xmm15, %xmm0
    mulsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, (%r15,%rcx,8)
    incq    %rcx
    jmp     .Lcloop
.Lcloop_done:

    xorq    %rbx, %rbx
.Lmainloop:
    cmpq    %r12, %rbx
    jge     .Lmain_done

    movq    %rbx, %rax
    imulq   $7, %rax
    leaq    (%r13,%rax,8), %r8

    movsd   32(%r8), %xmm0
    movsd   88(%r8), %xmm1
    movsd   144(%r8), %xmm2

    movapd  %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3

    movsd   (%r15,%rbx,8), %xmm4
    movsd   8(%r15,%rbx,8), %xmm5
    movsd   16(%r15,%rbx,8), %xmm6

    movapd  %xmm4, %xmm7
    minsd   %xmm5, %xmm7
    minsd   %xmm6, %xmm7

    movsd   8(%r8), %xmm8
    movsd   120(%r8), %xmm9

    subsd   %xmm8, %xmm9
    movsd   .Lhalf(%rip), %xmm10
    mulsd   %xmm10, %xmm9

    movapd  %xmm2, %xmm11
    subsd   %xmm0, %xmm11
    mulsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11

    movsd   .Lhalf(%rip), %xmm12
    mulsd   %xmm3, %xmm12
    comisd  %xmm12, %xmm11
    jb      .Lshock0

    movsd   .Lpointone(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    xorpd   .Lsignmask(%rip), %xmm13
    comisd  %xmm9, %xmm13
    jb      .Lshock0

    movq    $1, (%r14,%rbx,8)
    jmp     .Lshock_next
.Lshock0:
    movq    $0, (%r14,%rbx,8)
.Lshock_next:
    incq    %rbx
    jmp     .Lmainloop

.Lmain_done:
    movq    %rbp, %rsp      /* restore stack, discarding c array */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Ldone_all:
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
.align 8
.Lhalf:
    .double 0.5
.Lpointone:
    .double 0.1
