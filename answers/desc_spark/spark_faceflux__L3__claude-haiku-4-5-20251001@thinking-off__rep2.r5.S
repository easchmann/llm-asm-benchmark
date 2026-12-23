.globl spark_faceflux

.section .rodata
.align 8
const_1e_99: .double 1e-99
const_1e_36: .double 1e-36
const_13_12: .double 1.083333333333333
const_0p25: .double 0.25
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p1: .double 0.1
const_0p6: .double 0.6
const_0p3: .double 0.3
const_0p5: .double 0.5
const_2: .double 2.0
const_6: .double 6.0
const_1: .double 1.0

.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %rbx
    mov %r8, %r15
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    
    xor %r10, %r10
    
.loop_faces:
    cmp %r12, %r10
    jg .done
    
    mov %r10, %r11
    dec %r11
    
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    mov %r11, %rdx
    add $4, %rdx
    imul $56, %rdx
    
    movsd (%r13,%rcx), %xmm4
    movsd 8(%r13,%rcx), %xmm5
    movsd 16(%r13,%rcx), %xmm6
    movsd 24(%r13,%rcx), %xmm7
    movsd 32(%r13,%rcx), %xmm8
    movsd 40(%r13,%rcx), %xmm9
    movsd 48(%r13,%rcx), %xmm10
    
    movsd (%r13,%rdx), %xmm11
    movsd 8(%r13,%rdx), %xmm12
    movsd 16(%r13,%rdx), %xmm13
    movsd 24(%r13,%rdx), %xmm14
    movsd 32(%r13,%rdx), %xmm15
    movsd 40(%r13,%rdx), %xmm1
    movsd 48(%r13,%rdx), %xmm2
    
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -80(%rbp)
    
    movsd -40(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    
    comisd %xmm1, %xmm4
    jbe .zero_flux_face
    comisd %xmm0, %xmm4
    jb .zero_flux_face
    
    comisd %xmm1, %xmm11
    jbe .zero_flux_face
    comisd %xmm0, %xmm11
    jb .zero_flux_face
    
    comisd %xmm1, %xmm8
    jbe .zero_flux_face
    comisd %xmm0, %xmm8
    jb .zero_flux_face
    
    comisd %xmm1, %xmm15
    jbe .zero_flux_face
    comisd %xmm0, %xmm15
    jb .zero_flux_face
    
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -88(%rbp)
    
    movsd -72(%rbp), %xmm1
    mulsd %xmm15, %xmm1
    divsd %xmm11, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -96(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd %xmm5, %xmm2
    subsd %xmm0, %xmm2
    
    movsd -96(%rbp), %xmm0
    movsd %xmm12, %xmm3
    subsd %xmm0, %xmm3
    
    comisd %xmm3, %xmm2
    jbe .set_sl_r
    movsd %xmm3, %xmm2
.set_sl_r:
    movsd %xmm2, -104(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd %xmm5, %xmm2
    addsd %xmm0, %xmm2
    
    movsd -96(%rbp), %xmm0
    movsd %xmm12, %xmm3
    addsd %xmm0, %xmm3
    
    comisd %xmm2, %xmm3
    jbe .set_sr_l
    movsd %xmm3, %xmm2
.set_sr_l:
    movsd %xmm2, -112(%rbp)
    
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm10, %xmm0
    movsd %xmm0, -120(%rbp)
    
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd -80(%rbp), %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -104(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .check_sr_for_choice
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, 8(%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 16(%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 24(%r15,%rax)
    
    movsd -120(%rbp), %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 32(%r15,%rax)
    
    jmp .add_viscosity
    
.check_sr_for_choice:
    movsd -112(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .use_hll
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, (%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, 8(%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, 16(%r15,%rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, 24(%r15,%rax)
    
    movsd -128(%rbp), %xmm1
    addsd %xmm15, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm1, 32(%r15,%rax)
    
    jmp .add_viscosity
    
.use_hll:
    movsd -104(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm1, %xmm3
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    
    movsd %xmm0, %xmm9
    mulsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    
    movsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm0, %xmm3
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm10
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm11, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm10
    divsd %xmm2, %xmm10
    movsd %xmm10, (%r15,%rax)
    
    movsd %xmm1, %xmm3
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm8, %xmm3
    
    movsd %xmm0, %xmm9
    mulsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm15, %xmm9
    
    movsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm0, %xmm3
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm10
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm5, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm10
    divsd %xmm2, %xmm10
    movsd %xmm10, 8(%r15,%rax)
    
    movsd %xmm1, %xmm3
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm6, %xmm3
    
    movsd %xmm0, %xmm9
    mulsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm13, %xmm9
    
    movsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm0, %xmm3
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm10
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm10
    divsd %xmm2, %xmm10
    movsd %xmm10, 16(%r15,%rax)
    
    movsd %xmm1, %xmm3
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm7, %xmm3
    
    movsd %xmm0, %xmm9
    mulsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm14, %xmm9
    
    movsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm0, %xmm3
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm10
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm11, %xmm9
    mulsd %xmm12, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm10
    divsd %xmm2, %xmm10
    movsd %xmm10, 24(%r15,%rax)
    
    movsd %xmm1, %xmm3
    movsd -120(%rbp), %xmm9
    addsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    
    movsd %xmm0, %xmm3
    movsd -128(%rbp), %xmm10
    addsd %xmm15, %xmm10
    mulsd %xmm3, %xmm10
    
    movsd %xmm1, %xmm2
    mulsd -112(%rbp), %xmm2
    movsd %xmm9, %xmm3
    subsd %xmm10, %xmm3
    mulsd %xmm2, %xmm3
    
    movsd -104(%rbp), %xmm2
    mulsd -112(%rbp), %xmm2
    movsd -128(%rbp), %xmm9
    subsd -120(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm3, %xmm9
    
    movsd -112(%rbp), %xmm2
    subsd -104(%rbp), %xmm2
    divsd %xmm2, %xmm9
    
    movsd %xmm9, 32(%r15,%rax)
    jmp .add_viscosity
    
.zero_flux_face:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax)
    movsd %xmm0, 8(%r15,%rax)
    movsd %xmm0, 16(%r15,%rax)
    movsd %xmm0, 24(%r15,%rax)
    movsd %xmm0, 32(%r15,%rax)
    
.add_viscosity:
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    
    movsd %xmm5, %xmm2
    subsd %xmm12, %xmm2
    comisd %xmm1, %xmm2
    jb .next_face
    
    mulsd %xmm0, %xmm2
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm4, %xmm0
    subsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r15,%rax), %xmm0
    movsd %xmm0, (%r15,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 8(%r15,%rax), %xmm0
    movsd %xmm0, 8(%r15,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 16(%r15,%rax), %xmm0
    movsd %xmm0, 16(%r15,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 24(%r15,%rax), %xmm0
    movsd %xmm0, 24(%r15,%rax)
    
    movsd -120(%rbp), %xmm0
    subsd -128(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 32(%r15,%rax), %xmm0
    movsd %xmm0, 32(%r15,%rax)
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
